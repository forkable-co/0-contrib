## Versioning & consuming shared crates

The shared substrate is published from the infra repos and consumed **by pinned version**, so a fix
lands once and each app adopts it deliberately — never by vendoring or copy-paste.

1. **Where shared code lives.**
   - `0-libs` — the backend *substrate*: plumbing, including persistence helpers (auth, tenancy/RLS,
     command registry, HTTP scaffolding, authz). Crates are named `zero-<area>`.
   - `0-core` — *pure* domain cores and sector-agnostic capabilities: no persistence, no tenancy, no
     app kernel, so they are reusable by any app and by external consumers.
   - App-specific policy and glue stay in the app, in an **adapter** crate that depends on the shared
     crate and implements its ports.

2. **Semver.** Every published crate is semantically versioned: a breaking API or rule change is a
   MAJOR bump, a new backward-compatible capability MINOR, a fix PATCH. Each crate states its MSRV and
   keeps a CHANGELOG. For a domain core, a change to the rules is a rules change — version it as one.

3. **How apps pin.**
   - `0-libs`: pin all its crates to **one `rev`** per app (the substrate moves together); a rev move
     is its own PR.
   - `0-core`: pin each crate to its **own git tag** `<crate>-vX.Y.Z` (independent cores and
     capabilities adopt on their own cadence).
   - A package registry (e.g. crates.io) is optional and deferred; git-dep-by-tag/rev is the default
     and needs no registry. The infra repos are public, so a private app's CI resolves them with no
     token.

4. **The core/adapter boundary.** A published crate must not depend on any app's crates or an app's
   platform kernel. A `*-core` crate additionally must not depend on persistence, tenancy or a kernel
   — those live in an app-side adapter. Each shared repo enforces this with a CI boundary check.

5. **Adopting a bump** is its own PR in the consuming app: move the pinned rev/tag, let CI (the drift
   gate plus the app's own tests) prove it, merge.
