## Release metadata, signing & channels

Every deployable in the suite is a chart in `oci://ghcr.io/forkable-co/charts` (an app, `id0`,
the `gateway`, or the `suite` umbrella). A deployment is upgraded **in place** from that registry
— by hand today, by the `updater` admin UI tomorrow (see `0-contrib/docs/app-upgrade-workflow.md`).
For that to be safe and legible, a published chart must **describe itself** and **prove its
origin**. This standard is the contract the catalog reads; `versioning.md` governs the *source*
pins compiled into the image, this governs the *artifact* that ships.

1. **Signed provenance, no exceptions.** Every chart (and its image) is pushed with a **cosign**
   signature over its **digest**, verifiable against the forkable-co public key. A consumer
   (the `updater`, or a human) pins by digest and **verifies the signature before offering or
   applying** a version. Only the official registry is trusted; the allowlist lives in the
   consumer's config, never in caller-supplied input.

2. **Self-describing annotations.** Each chart carries OCI annotations (set at release, from the
   repo — never hand-typed into the registry):
   - `org.forkable.notes` — a human release-notes body or URL, written for a **non-technical
     admin** (what changed, any action needed), not a changelog dump.
   - `org.forkable.provides` / `org.forkable.requires` — the **compatibility-contract** versions
     this artifact speaks (e.g. `token-contract=v1`, `enter-seam=v2`). An app that validates the
     Keycloak token *requires* a token-contract range; `id0`/`gateway` *provide* one.
   - `org.forkable.provenance` — the substrate revs it was **built against** (`0-libs` rev,
     `0-core`/`0-ui` tags), so "adopts `zero-tenant` 0.5" is visible without reading source.
   - `org.forkable.migrations` — `none` | `reversible` | `irreversible`, so the UI knows whether
     a one-click rollback is honest (a completed DB migration is **not** undone by `helm rollback`).

3. **Semver tells the consumer how to treat a move.** Chart `version` is semver (and the chart's
   `appVersion` is the image tag). Patch/minor within a line is routine; a major, or an
   `irreversible` migration, must be surfaced as a gated, explicitly-confirmed upgrade.

4. **The umbrella release is the unit of truth.** The `suite` umbrella pins a set of subchart
   versions **proven together** (`helm template`/`lint` + the end-to-end gate). That set is the
   **compatibility matrix**: a component version is "green" only if its `requires` is satisfied by
   everything else in the set. A per-component upgrade is allowed **only inside a published
   umbrella's green range** — never a loose, unchecked bump.

5. **Channels.** Umbrella releases publish to a **channel**: `stable` (default) or `edge`. A
   deployment subscribes to one; a consumer only offers versions from the subscribed channel.
   A chart is promoted between channels by re-tag, not rebuild — the digest and signature carry.

6. **Released once, from CI.** Annotations, signature and channel tag are applied by the shared
   release workflow (`0-common-actions`), driven off the repo's tag — so every app gets the same
   metadata for free and a release is reproducible from the tag alone. A chart missing its
   signature or `provides`/`requires` annotations is treated as **not offerable**.
