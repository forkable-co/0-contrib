# Platform updates — a TrueNAS-style upgrade workflow for the suite

**Status:** proposed · **Date:** 2026-12-30 · **Scope:** suite-wide update discovery + apply,
the admin `/admin` shell, chart release metadata · **Related:**
[`identity-architecture.md`](identity-architecture.md) (the `/admin` surface + admin scopes),
[`platform-identity-and-shell.md`](platform-identity-and-shell.md) (the gateway shell),
[`../standards/versioning.md`](../standards/versioning.md) (consume-by-pinned-version)

## 1. The problem

A suite deployment is **one Helm release of the `suite` umbrella chart**. Its moving parts —
Keycloak, `id0`, the `gateway`, and each enabled app (`word0`, `grid0`, …) — are OCI subcharts
in `oci://ghcr.io/forkable-co/charts`, each pinned by chart `version` → image `appVersion`. The
apps release frequently, and the shared substrate (`0-core`, `0-libs`, `0-ui`) moves underneath
them, so apps re-release to adopt it. Today adopting any of that means a human bumps a pin in
`charts/suite/Chart.yaml`, runs `helm dependency build`, and `helm upgrade`s.

The suite is sold to **non-technical admins** (identity model 1, "single org, self-deploy"). They
must not touch Helm, a registry, or a terminal. They need what TrueNAS SCALE's **Installed
Applications** page gives: a list of what they run, an "Update available" badge when something is
newer, a plain-language "what's new", and a **single button** to apply it — safely, with rollback.

The README of `suite` already names this gap: *"Not yet done: … a suite admin UI over id0."* This
is that UI's **Updates** area, plus the service and release metadata behind it.

## 2. What "an update" actually is — the version topology

There are three version planes; only two are things an admin can *deploy*.

| Plane | Example | Deployable at runtime? |
|---|---|---|
| **Umbrella release** (the bundle) | `suite 0.2 → 0.3` | **Yes** — the tested set of subchart pins |
| **Component chart** | `word0 0.22.1 → 0.23.0`, `gateway 0.2.0 → 0.3.0` | **Yes** — a subchart version → image tag |
| **Source substrate** | `0-core`, `0-libs`, `0-ui` git tags/revs | **No** — compiled into images at build time |

The substrate (`versioning.md`: pin `0-libs` by one `rev`, `0-core` by per-crate tag) is a
**build-time** dependency. "`0-core` has an update" is therefore **not a runtime action** — it
shows up as a new *component* release whose notes say *"adopts `zero-tenant` 0.5, `grid-core`
v1.2"*. The runtime-updatable **"0" platform pieces** are `gateway`, `id0`, and Keycloak; the
apps are the rest.

**Decision — the default updatable unit is the umbrella release (the bundle), not the loose
component.** The apps change independently upstream, but a suite deployment is a *composition*
with contracts between the parts (the Keycloak **token contract** between `id0`/`gateway`/apps,
the `/enter` seam). Upgrading `word0` alone can break that contract. So:

- The suite publishes **umbrella releases** — each a set of subchart pins proven together
  (`helm template`/`lint` + an end-to-end gate). This is the safe, compatibility-guaranteed unit.
- The UI still *itemises per component* (so it reads like TrueNAS's per-app list, and the admin
  sees "word0 0.22 → 0.23, gateway unchanged, …") and shows each component's substrate
  provenance — but **applies the set**.
- A per-component upgrade is an **Advanced** path, offered only inside a declared
  **compatibility range** (§6).

This directly answers *"the other apps will also change frequently"*: they change upstream, get
bundled and tested into a suite release, and the admin adopts the **bundle**.

## 3. The shape of the solution

```
                 gateway  /admin  (the @forkable-co/ui shell, suite-admin gated)
                    │  "Updates (2)"  ── proxies caller token, like it already does to id0
                    ▼
          ┌───────────────── updater (new platform service) ─────────────────┐
          │  catalog   ── lists chart tags in ghcr, reads annotations, cosign │
          │  installed ── reads the live Helm release + running image tags    │
          │  diff      ── per-component status + the newest compatible bundle │
          │  executor  ── applies: [A] in-cluster helm   or   [B] GitOps      │
          └───────────────────────────┬──────────────────────────────────────┘
                                       │ helm upgrade --atomic --wait  (namespace-scoped RBAC)
                                       ▼
                         the suite Helm release (this namespace)
```

Four capabilities behind one admin-gated REST API, surfaced in the existing `/admin` shell.

### 3.1 Catalog — what's available

- **Source of truth:** `oci://ghcr.io/forkable-co/charts`. List tags per chart via the OCI
  registry API; include the umbrella itself and the upstream `keycloakx`.
- **Per version, read chart `version` + `appVersion` + OCI annotations we stamp at release
  (§7):** a release-notes body/URL, the **compatibility contract** it *provides*/*requires*
  (e.g. `token-contract: v1`), and **source provenance** (`0-core`/`0-libs`/`0-ui` revs it was
  built against — stamped from the app's pins into the chart).
- **Trust / supply-chain:** pin by **digest**; **verify a cosign signature** against the
  forkable-co public key before a version is ever *offered* or *applied*. Only the official
  registry is trusted — the allowlist lives in the updater's own config, never caller-supplied.
  (Consistent with `security.md`'s posture and `versioning.md`'s consume-by-pinned-version.)
- **Channels:** a deployment subscribes to `stable` (default) or `edge`; only matching umbrella
  releases appear.

### 3.2 Installed — what's running

- The **live Helm release is the source of truth**: read the computed values and the pinned
  subchart versions from the release Secret (`sh.helm.release.v1.<name>.vN`) in this namespace.
- Cross-check against the **running pods' image tags** (the observed state). A mismatch means
  an upgrade is in flight → status `updating`.

### 3.3 Diff — "update available"

- Per installed component, compare against the channel's newest **compatible** version. Classify
  by semver: patch/minor within the pinned line = *routine*; crossing a minor/major = *feature* /
  *breaking*, needing explicit confirm + migration notes.
- Per-component status: `up-to-date` · `update (patch|minor|major)` · `blocked` (its newest is
  incompatible with another installed component's contract).
- The headline the badge shows: **"Suite 0.3 available"** when a newer all-compatible bundle
  exists.

### 3.4 Executor — the apply action

The privileged, risky part. Keep it behind an **`Executor` interface** with two backends so the
catalog/diff/UI are identical regardless of how a deployment applies:

- **Executor A — in-cluster Helm (default; the TrueNAS model).** The updater runs as a
  Deployment with a **namespace-scoped** ServiceAccount (get/list/watch/patch its own workloads,
  create migration Jobs, read its release Secrets — **never** cluster-admin, never another
  namespace). It runs `helm upgrade --install --atomic --wait` of the umbrella (bumping the
  subchart pins to the target bundle), streams progress, health-gates on readiness, and on
  failure `--atomic` auto-reverts the manifests; a user-visible **Roll back** calls
  `helm rollback`. This is the right default for the **clone-and-run** product.
- **Executor B — GitOps (opt-in, for customers running Argo/Flux).** "Apply" commits the new
  pins to a desired-state repo; the customer's reconciler syncs. Cleaner audit and native
  rollback (git revert), no in-cluster privileged mutator — but needs git write creds + a
  reconciler. The same UI drives it.

## 4. The UI — the TrueNAS part

Lives in the `gateway` **`/admin`** shell (which already proxies the caller's token to `id0`;
it gains an `UPDATER_URL` and proxies the same way), built **entirely with `@forkable-co/ui`**
(mandated by `ui.md`; use `Card`, `List/ListRow`, `Chip`, `Dialog`, `Button`, `Tabs`).

- **Badge** in the `SuiteHeader`: *"Updates available (2)"* when the channel has a newer bundle.
- **Updates page:** a **card per component** — icon, display name, current → available version,
  a **"What's new"** expander (release notes + the `0-core`/`0-libs`/`0-ui` provenance + any
  migration warnings), and a status `Chip` (up-to-date / update / breaking / blocked).
- **Primary CTA:** **"Update suite to 0.3"** — applies the tested bundle. A collapsed
  **Advanced** section lets a power admin move a single component inside its compatible range.
- **Apply view:** a live progress list (per component: *pull → migrate → roll → healthy*) over
  **SSE** (the suite already runs SSE — see `word0`'s live transport), ending in success or a
  failure card with **Roll back**. Pre-flight gates: a **snapshot/backup** reminder before any
  major on a DB-bearing component, and a maintenance-window note.
- **Role-gating:** `suite-admin` only, validated exactly as `id0` validates it. Per the three
  identity models (`identity-architecture.md` §3): the **self-deploy** org-admin sees and drives
  it; **MSP/hosted** per-org admins do **not** upgrade shared infra — the MSP/Forkable
  super-admin does, centrally. Visibility follows the admin scope already defined there.

## 5. Phasing

1. **Read-only "Updates available"** — catalog poll + diff + the badge/list + release notes.
   **No apply.** Delivers the *"word0 has an update"* visibility immediately at zero risk, and is
   useful even while upgrades stay manual.
2. **One-click apply for safe upgrades** — Executor A, `--atomic --wait`, limited to
   no-migration / patch / minor bundles, with one-click rollback.
3. **Majors + migrations** — ordering, snapshot hooks, non-reversible acknowledgement,
   maintenance windows (§6).
4. **GitOps executor (B)** + MSP/hosted central control + signature-enforcement hardening.

## 6. Safety & correctness — the hard parts

- **DB migrations are the chief risk.** Each app owns its migrations, run as a chart
  hook/Job on upgrade. The updater **orders** components from the compatibility matrix — the
  identity set (Keycloak/`id0`/`gateway`) upgrades before apps that depend on a new token claim —
  and gates success on migration-Job completion **and** readiness.
- **Rollback is not symmetric.** `helm rollback` reverts *manifests*, not a **completed DB
  migration**. So: upgrades with non-reversible migrations are flagged *"not auto-reversible —
  snapshot first"*, require an explicit acknowledgement, and offer a **pre-upgrade DB snapshot**
  step where the app supports it. No-migration / reversible upgrades get true one-click rollback.
- **Compatibility matrix.** Chart annotations declare `provides`/`requires` contract versions;
  the updater validates them before *offering* or *applying*. The **umbrella release is the
  canonical known-good set**; per-component moves are checked against it, which is why the bundle
  is the default unit (§2).
- **Atomicity & concurrency.** `helm upgrade --atomic --wait`; a per-release **lock** so only one
  apply runs at a time; the API rejects concurrent applies.
- **Audit.** Every apply is logged (who · what · from → to · result), surfaced in the UI history.

## 7. Who builds what

- **`0-contrib`** (this repo): this design doc, plus two standards additions —
  (a) a **release-metadata standard**: every chart stamps OCI annotations (release-notes,
  `provides`/`requires` contract versions, source provenance) and is **cosign-signed**;
  (b) extend `versioning.md` with the **channel + compatibility-matrix** rules.
- **`suite`** (umbrella): the channel definition, the compatibility matrix as umbrella metadata,
  the updater bundled as a component, and a release workflow that stamps annotations + signs.
- **a new platform service** (catalog + diff + executor + the REST API). See the open decision on
  name and language in §8.
- **`gateway`**: the `/admin` **Updates** area, proxying to the updater as it already proxies to
  `id0`; built on `@forkable-co/ui`.
- **`0-common-actions`**: the shared release workflow step that stamps + signs chart annotations,
  so every app repo gets it for free.

## 8. Open decisions

These are genuine architectural forks; recommendations given, to confirm before building.

1. **Executor default — in-cluster Helm (A) vs GitOps (B).** *Recommend A* for the clone-and-run
   product (no Argo assumed), with the `Executor` interface so B drops in for ops-heavy customers.
2. **Updater language — Rust vs Go.** *Recommend Rust* to match `id0`/`gateway` (`zero-http`
   error contract, one toolchain, the house rules in `rust.md`), driving upgrades via the
   Kubernetes API + shelling to the pinned `helm` binary. **Go** is the alternative *only* if we
   want the native Helm SDK badly enough to run a second toolchain — it buys less than it costs.
3. **Component name.** `naming.md` says platform repos are `0-<thing>`, but runtime services in
   practice use plain words (`gateway`). *Recommend* a plain-word runtime name — **`updater`** —
   and a one-line amendment to `naming.md` acknowledging the runtime-service exception.
4. **Default updatable unit — bundle vs per-component.** *Recommend the bundle* (§2); per-component
   stays an Advanced, range-checked path.

## 9. Consequences

- Non-technical admins get the TrueNAS loop (see → read notes → one button → rollback) without a
  terminal, and the *"word0 has an update"* visibility lands in phase 1 with zero deploy risk.
- A new privileged in-cluster component exists — mitigated by namespace-scoped RBAC, `suite-admin`
  gating, signature verification, a registry allowlist, dry-run confirms, and an audit log.
- Release discipline tightens: every chart must carry signed metadata (notes, contracts,
  provenance) — enforced once in `0-common-actions`, paid by every app.
- The compatibility matrix makes the umbrella the unit of truth, which is also what keeps the
  frequently-moving apps from drifting the composition apart.
