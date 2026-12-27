# Platform identity & shell — packaging the 0 suite as one product

**Status:** proposed · **Date:** 2026-12-24 · **Scope:** suite-wide identity, tenancy and cross-product navigation

> **Identity decision superseded:** this doc's original choice — id0 built on `zero-auth` with
> Keycloak as an "escape hatch" — is replaced by
> [`identity-architecture.md`](identity-architecture.md): **Keycloak is the IdP engine and id0
> becomes a thin identity-api over it**, with real federation and Keycloak Organizations. The
> entitlement model, the gateway/shell, and the app token-validation seam below still stand.

> **Resource stance extended:** §10's "products own resources … no app's documents change" is refined by
> [`platform-content-and-capabilities.md`](platform-content-and-capabilities.md): documents become a shared
> **content plane** with renditions, and capabilities (e.g. render-to-PDF, sign) compose **across** apps, so
> a document authored in one app can be acted on by another with no download/upload. Tenancy and in-product
> authorization are preserved exactly as below.

The 0 suite is a set of self-hostable apps (word0, grid0, care0, plan0, type0, …) over a shared
substrate ([`0-libs`](https://github.com/forkable-co/0-libs) crates, standards in this repo, and the
shared frontend in [`0-ui`](https://github.com/forkable-co/0-ui) — see [`0-ui-design.md`](0-ui-design.md)).
Today each app is also its **own** product: its own login, its own user directory, its own org table.

This doc records the plan to let an operator **deploy a chosen subset of the suite as a single product** —
one sign-in, SSO, and a shell to move between the deployed apps (and add more later) — the way Atlassian
(Jira/Confluence), Google Workspace and Microsoft 365 present many products as one. It is a **design record,
not a standard**; the enforceable rules it leans on live in [`standards/auth.md`](../standards/auth.md) and
[`standards/security.md`](../standards/security.md).

## 1. The goal

A customer says "we want **care0 + word0**, our own deployment." They should get:

- **One identity.** A person signs in once and is the same person in every deployed app.
- **SSO**, including — eventually — federation to the customer's own IdP (SAML/OIDC), SCIM provisioning.
- **One org directory.** Membership, roles and admin are managed once, not per app.
- **A shell** — a consistent header with an app switcher — so the deployed apps feel like one product, and
  a new app can be switched on without a migration.
- **No lock-in** (`core.md` §5) and **structural tenant isolation** (`core.md` §4) preserved throughout.

## 2. Where we are (the gap)

- `zero-auth` is **primitives only**: argon2 hash/verify, constant-time credential verify, lockout, API
  tokens, and "resolve a `CurrentUser` from a session/bearer". By design it does **not** own identity.
- **Each app owns `signup`/`login` and its own `tenants` / `users` / `memberships` tables** (policy lives in
  the app, per `auth.md`). Sessions are a cookie over a per-app Postgres session store.
- Result: two deployed apps are **two user directories and two logins**. There is no shared org, no SSO, no
  cross-product nav. [`0-ui`](https://github.com/forkable-co/0-ui) has tokens but **no shell** yet.
- One asset already in the org: a **Keycloak** OIDC realm runs in the Kotahi/Karo infra — a proven
  self-hostable IdP we can lean on for enterprise SSO.

## 3. The principle every multi-product suite follows

Atlassian, Google Workspace and M365 — and the modern B2B stack (WorkOS, Auth0 **Organizations**, Clerk) —
all converge on one rule:

> **Products own resources, not identity.** There is one identity, one org directory, and **per-org product
> entitlements**, with a thin shared shell on top. A product never stores users; it trusts a central
> authority and keeps only a projection of who the caller is.

The 0 suite does the opposite today. This doc is that inversion.

## 4. Target architecture

```
                         ┌─────────────────────────────────────────────┐
  acme.forkable.app ───▶ │  gateway  (one per customer deployment)      │
                         │  · TLS · routes /word /grid /care · session  │
                         │  · workbook/doc node-affinity (ADR 0006)     │
                         └───────┬───────────────┬───────────────┬──────┘
                                 │               │               │
                         ┌───────▼──────┐ ┌──────▼──────┐ ┌──────▼──────┐
                         │   word0      │ │   grid0     │ │   care0     │   apps = OIDC clients
                         │  (resources) │ │ (resources) │ │ (resources) │   keep a user↔org projection
                         └───────┬──────┘ └──────┬──────┘ └──────┬──────┘
                                 │  OIDC / shared session        │
                         ┌───────▼───────────────────────────────▼──────┐
                         │  id0   — identity + org service (new)         │
                         │  users · orgs · memberships · entitlements    │
                         │  OIDC provider (built on zero-auth)           │
                         │  └─ federates to Keycloak / customer IdP      │
                         └───────────────────────────────────────────────┘
```

Five parts; only **id0** and the **gateway** are new services, and the **shell** is new UI.

1. **`id0` — a shared identity + org service.** The canonical owner of `users`, `orgs`, `memberships`,
   and `entitlements(org → product)`. It speaks **OIDC** so apps stay decoupled and enterprise SSO
   federation is free later. Built on `zero-auth` (keeps the single-binary, self-host ethos); **Keycloak is
   the documented escape hatch** for customers who require SAML/their own IdP (already operated for Kotahi).
2. **Apps become OIDC clients.** They keep `CurrentUser { user_id, org_id }` but **source it from id0**
   instead of app-local login. App `signup`/`login` handlers retire; `require_user` validates the shared
   session/token. Each app keeps a thin **projection** (`app_user`: id0 subject → local row) so RLS and
   `zero-authz` keep working unchanged.
3. **Entitlements gate the suite.** "care0 + word0 only" = an org provisioned with those two entitlements.
   The shell shows only entitled apps; the gateway only routes to deployed ones. Adding a product later =
   grant the entitlement + deploy its chart — no identity migration.
4. **Gateway, one per deployment.** One domain routing `/word`, `/grid`, `/care` to each service, terminating
   TLS, carrying the shared session cookie on the parent domain (or validating the OIDC token). Also the
   right home for the per-workbook/doc **node-affinity** routing (grid0 ADR 0006 / word0 equivalent).
5. **Shell + app launcher in `@0/ui`.** A shared header — org/user menu + an app switcher listing the org's
   entitled apps — is what makes heterogeneous apps *feel* like one product. Cheap to build, high payoff, and
   the natural first home for the `0-ui` component set ([`0-ui-design.md`](0-ui-design.md)).

## 5. Data model (owned by id0)

Canonical in id0; apps hold only the projection in §6. Illustrative, Postgres:

```sql
-- One person, suite-wide. No passwords here if federating; argon2 hash (zero-auth) if id0 is the IdP.
create table users (
  id            uuid primary key default gen_random_uuid(),
  email         citext unique not null,
  display_name  text not null,
  password_hash text,                         -- null when the user is federated (SSO)
  created_at    timestamptz not null default now()
);

-- One customer organisation, suite-wide (replaces each app's per-app "tenant").
create table orgs (
  id        uuid primary key default gen_random_uuid(),
  slug      text unique not null,
  name      text not null,
  idp       text not null default 'id0'       -- 'id0' | 'keycloak' | 'saml:<conn>' …
);

-- Who belongs to an org, and their suite-level role.
create table memberships (
  org_id   uuid not null references orgs(id),
  user_id  uuid not null references users(id),
  role     text not null,                     -- 'owner' | 'admin' | 'member'
  primary key (org_id, user_id)
);

-- The products that exist and which an org may reach. "Deploy a subset" = rows here.
create table products (
  key   text primary key,                     -- 'word0' | 'grid0' | 'care0' | …
  name  text not null
);
create table entitlements (
  org_id      uuid not null references orgs(id),
  product_key text not null references products(key),
  status      text not null default 'active', -- 'active' | 'suspended'
  primary key (org_id, product_key)
);
```

Per-app, *in-product* authorization (who can edit which workbook/document) stays where it is — the
`zero-authz` ReBAC tuples inside each app. id0 answers "who are you and which org/products", not
"which workbook".

## 6. The id0 ↔ app contract

An app never queries id0's user tables. It receives identity at the request boundary and keeps a projection:

1. **Session / token.** The gateway presents each app with either (a) the shared session cookie id0 issued,
   or (b) an OIDC ID/access token. The token's claims carry `sub` (user), `org` (active org), `roles`, and
   the `entitlements` for that org.
2. **`require_user` validates, doesn't authenticate.** It verifies the id0 session/token signature and
   extracts `CurrentUser { user_id, org_id }` from claims — the same struct apps already use. No app login
   code remains.
3. **Local projection for RLS.** On first sight of an id0 `(sub, org)`, the app upserts an `app_user`
   (id0 subject → local uuid) and maps `org` → its RLS `tenant_id`. Every query still runs inside
   `zero-tenant::begin_tenant` with `app.tenant_id` set — **RLS is unchanged**; only the *source* of
   `tenant_id` moves from app signup to id0.
4. **Entitlement check.** Before serving an app, the gateway (and defensively the app) checks the org holds
   an `active` entitlement for that product. No entitlement → not routed, not shown in the switcher.

Net change to an app: delete `signup`/`login`, repoint `require_user` at the id0 session, add an `app_user`
projection table and upsert. `zero-tenant`, `zero-authz`, migrations and every resource table are untouched.

## 7. Deploying a subset

- **Umbrella Helm chart.** `id0` + `gateway` + the chosen app charts (each app already ships one, e.g.
  grid0's `charts/grid0`) + Postgres (shared instance with per-app schemas, or per-app DBs + an id0 DB).
  "care0 + word0" is a values file listing those two sub-charts.
- **Seeder.** Provisions the org, its owner user, and its entitlements. Adding a product later = add its
  entitlement + enable its sub-chart; no identity migration, no user re-invite.
- **Branding.** Per-org name/logo/theme via `@0/tokens`, injected at the shell — one knob, all apps.

## 8. Phasing — easy first, enterprise last

- **Phase 0 — shared session (fastest path to the demo).** Stand up id0 + a gateway on one parent domain;
  issue a shared session the deployed apps trust; retire app logins behind it. Delivers "sign in once, move
  between care0 + word0". **Lock the §5 schema now** so it is OIDC-forward-compatible.
- **Phase 1 — OIDC + entitlements + shell.** id0 becomes a real OIDC provider; apps become clients; the app
  switcher ships in `@0/ui`; entitlements gate routing and nav.
- **Phase 2 — enterprise.** SSO federation (SAML/OIDC to the customer's IdP) + SCIM directory sync + an
  admin console — via id0, or by delegating to the Keycloak realm already operated for Kotahi.

## 9. Decisions to make

1. **id0 on `zero-auth`, or adopt Keycloak as the IdP?** Recommended: **build id0 on `zero-auth`** (keeps the
   single-binary self-host story and one house style) and **federate to Keycloak** only for customers who
   demand enterprise SSO. Revisit if enterprise SSO is needed on day one.
2. **One Postgres (schema-per-app) or per-app DBs + an id0 DB?** Shared instance is cheaper to operate and
   fine at suite scale; per-app DBs give stronger blast-radius isolation. The `WorkbookStore`-style seams
   already make bytes/stores pluggable, so this is an ops choice, not a code fork.
3. **Cookie-session-at-gateway first, or OIDC from day one?** Cookie is the quickest Phase 0; OIDC is the
   durable target. Design the token claims (§6) now either way so Phase 0 doesn't paint us in.
4. **Org = suite-wide tenant.** Confirm every app can map its current per-app `tenant_id` onto a shared
   `org_id` (grid0 and word0 both already key RLS on a single tenant uuid — so yes).

## 10. What this does *not* change

- **RLS tenant isolation** (`core.md` §4) — every query still runs inside a tenant scope; only the *origin*
  of `tenant_id` moves to id0.
- **In-product authorization** — `zero-authz` ReBAC tuples stay inside each app.
- **Self-hostability / no lock-in** (`core.md` §5) — id0 is self-hosted too; Keycloak and the whole suite
  run on the operator's own infra; data stays exportable.
- **App resource models** — no app's documents/workbooks/migrations change.

## 11. Next steps

1. Agree §9's decisions.
2. Freeze the §5 schema and the §6 token claims as the stable contract.
3. Scaffold `id0` (zero-auth + the §5 tables + a minimal OIDC/session endpoint) from
   [`0-app-template`](https://github.com/forkable-co/0-app-template).
4. Add the shell + app switcher to [`0-ui`](https://github.com/forkable-co/0-ui) (`@0/ui`).
5. Convert **one** app (grid0 or word0) to an id0 client as the reference integration; capture the diff as
   the migration recipe for the rest.
