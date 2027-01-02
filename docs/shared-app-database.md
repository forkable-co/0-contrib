# Shared app-state database — one Postgres instance, a database + role per app

**Status:** proposed · **Date:** 2027-01-03 · **Scope:** the default deployment topology for apps'
*own* (non-content-plane) Postgres, now that file0 owns the content plane

This builds on [`backend-agnostic-deployment.md`](backend-agnostic-deployment.md) (the per-app
`externalDatabase` toggle already exists) and assumes the content plane of
[`content-plane-phasing.md`](content-plane-phasing.md) (file0 is the one docstore **service**; it owns
documents, renditions, bytes and per-document authz in **its own** database). It changes only where each
app's *remaining* state lives. It preserves [`security.md`](security.md) in full — RLS and a NOSUPERUSER
role per app are unchanged.

## 1. The observation

Once an app is a file0 **client** — bytes, renditions, version history and per-document sharing live in
file0 — its own database is a thin slice: session/lockout rows, a little app-specific metadata, and
(until the shared `zero-authz` store lands) its per-document tuples. Running a **whole Postgres server
per app** to hold that is disproportionate: it multiplies operator surface (N servers to patch, back up,
monitor, size) for data that would fit comfortably as one small tenant among many.

The content plane already made the heavy, growing data (document bytes) file0's concern. This note draws
the matching conclusion for the light data that remains.

## 2. The decision

**The suite's default is one shared Postgres *instance* per deployment, with a dedicated database and a
dedicated NOSUPERUSER role per app** — not a Postgres server per app, and **not** one shared database
with every app's tables mixed together.

- **Database + role per app** keeps each app's schema fully isolated: its NOSUPERUSER role can reach only
  its own database, and RLS inside it is unchanged. An app needs **no code change** — it still receives a
  single `DATABASE_URL` pointing at its own database; only the host is now shared.
- **Not** schema-per-app in one database: that saves little over database-per-app and complicates
  roles/`search_path`/RLS. Database-per-app is the cleaner isolation boundary.
- **Not** shared tables: that would couple apps and is exactly what app independence (core.md rule 9)
  forbids.

The content-plane database stays **file0's own** regardless — this note is about app-state, a separate
concern. file0's database MAY itself be one more database on the shared instance, but it is still file0's
alone (only file0's role reaches it).

## 3. Why this preserves the standards (not a relaxation)

`security.md` requires that each app connect as a NOSUPERUSER role and that tenant tables enforce RLS.
Both hold unchanged: a database-per-app on a shared instance still gives each app its own NOSUPERUSER
role and its own RLS-policed tables. The **critical instance-level detail** a shared server adds — and
this note makes a requirement — is that Postgres lets any role `CONNECT` to any database by default, so
provisioning MUST:

- `REVOKE CONNECT ON DATABASE <app> FROM PUBLIC;` and `GRANT CONNECT` only to that app's role;
- create each app role as `NOSUPERUSER NOCREATEDB NOCREATEROLE`, owning only its own database's objects;
- keep the superuser/owner connection for migrations only (as today).

With those, one instance is as isolated between apps as N instances were — the isolation boundary moves
from "separate server" to "separate database + locked-down role," which is a first-class Postgres
boundary, not a convention.

## 4. What already exists vs. what's needed

**Exists** (per `backend-agnostic-deployment.md` §3b): every app chart has the
`postgresql.enabled=false` + `externalDatabase.url` toggle, and the apps are env-driven
(`DATABASE_URL`). So pointing every app at one instance is *already possible by hand* today — there is no
app code to write.

**Needed** (all deployment/infra, no app code):

1. **Umbrella-provisioned shared Postgres.** The `suite` chart brings up one Postgres (bundled for
   turnkey self-host; externalizable to a managed/HA instance via the same toggle) instead of each app
   bundling its own.
2. **Per-app database + role provisioning.** An idempotent init step (a Job / initdb script, keyed off
   the enabled-apps set) that, for each enabled app, creates its database and its locked-down NOSUPERUSER
   role per §3, and stores the DSN in a Secret the app reads as `DATABASE_URL`.
3. **Flip the umbrella defaults.** For each app dependency: `postgresql.enabled=false`,
   `externalDatabase.url` → that app's database on the shared instance.
4. **Keycloak `externalDatabase` passthrough — already shipped** (the suite's `keycloak-db-config.yaml` +
   `keycloak.externalDatabase`). `backend-agnostic-deployment.md` §5.5 flagged it as a gap, but it is in
   place: an operator can already point Keycloak at any managed instance. So co-locating Keycloak on the
   shared instance (§6 tier 2) needs no new work — just values.
5. **Per-app standalone charts keep the bundled-Postgres option.** Installing one app on its own (outside
   the umbrella) still defaults to a bundled Postgres; the shared instance is the *umbrella* default, so a
   single-app install stays turnkey.

## 5. deck0 specifically

deck0 is the newest app and is **not in the `suite` umbrella yet**, and has no `FILE0_URL`. It already
reads `DATABASE_URL` and its chart already supports `externalDatabase.url`, so it is **already compatible**
with this model — no code change. Its onboarding is: add it to the umbrella as a file0 client (content-
plane wiring is its own slice), pointed at its database on the shared instance. deck0 is a clean first
mover precisely because it has no legacy standalone deployments to migrate.

## 6. Decisions to confirm

1. **Keycloak on the shared instance, or its own?** Recommended: **its own Postgres by default**, with the
   passthrough (need #4) making co-location *possible* but not default. The consolidation rationale of §1
   does not extend to Keycloak: the apps got thin because file0 took their content, but Keycloak never got
   thin — it is the IdP's system of record (users, realms, org membership, credential hashes, sessions,
   event logs). Three reasons to keep it separate:
   - **Blast radius.** Keycloak is the suite's root of trust — sign-in everywhere depends on it. A
     separate instance stops a noisy-neighbour app, a bad app migration, or shared-instance maintenance
     from taking auth down with it.
   - **Lifecycle mismatch.** Keycloak runs its own Liquibase migrations on its release cadence (pinned
     26.8.4), independent of the apps; co-locating couples two very different upgrade rhythms.
   - **Sensitivity.** Identity data is the highest-value target; a dedicated instance is a cleaner
     isolation/audit boundary than one more database on the shared box.

   So it is a three-tier choice, not binary:

   | Tier | Keycloak database | For |
   |---|---|---|
   | Default / production | its own Postgres **instance** | blast-radius + lifecycle + security isolation |
   | Small single-box self-host | its own **database + role** on the shared instance (via the passthrough) | operators who genuinely want one server |
   | Never | sharing a database / tables with apps | — |

   *Separate server* is the default; *separate database on the shared server* is an opt-in for minimal
   deployments; *shared database* is off the table.
2. **Connection budget.** One instance now fields every app's pool. Size `max_connections` for the sum, or
   front it with pgbouncer; document the default for the turnkey bundle.
3. **Timing vs. the shared `zero-authz` store** (`platform-content-and-capabilities.md` §10 #5). That
   change further thins app databases (sharing tuples leave too). This topology is independent of it and
   can land first; they compound.

## 7. Migration & rollout

- **New/turnkey installs:** the umbrella default simply becomes the shared instance — nothing to migrate.
- **Existing per-app-Postgres installs:** consolidate by `pg_dump` each app database → `pg_restore` into
  the shared instance, create the locked-down role, repoint `externalDatabase.url`, retire the old
  Postgres. Reversible (keep the old instance until verified); a documented runbook, not a code path.
- **Single-app installs** are unaffected (they keep bundling).

## 8. What this does not change

- **RLS tenant isolation** and **NOSUPERUSER app roles** — preserved exactly (§3).
- **App independence** (core.md rule 9) — each app still owns a private database; no shared tables.
- **The content plane** — file0 remains the one docstore service with its own database.
- **No lock-in / self-host** — the shared instance is bundled-by-default and externalizable to any managed
  Postgres, same as today.
