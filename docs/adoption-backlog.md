# Storytold-model adoption backlog

Tracking the shift of the 0 suite toward the structure of the open-source
[ArtCraft / Craft](https://github.com/storytold) org (craft-contrib, craft-libs, craft-common-actions,
craft-i18n, app template, layering checks). Most-valuable first.

- [x] **Platform bootstrap** — `0-contrib` (standards + `AGENTS.md` render), `0-libs`
  (`zero-tenant`/`zero-auth`), `0-common-actions` (`check-agents` drift gate + `bump-agents`),
  `0-app-template`.
- [x] **Adopt in the lightweight apps** — plan0 and type0 consume `zero-auth` (and plan0 `zero-tenant`),
  pinned by one rev.
- [x] **Suite-wide sqlx 0.9** alignment so `zero-tenant` is shareable.
- [x] **Command layer + MCP** — `zero-command` (registry + MCP surface); plan0's cards route through it as
  single-writer, exposed at `POST /v1/mcp`.
- [x] **Standards parity (this doc's PR)** — add `accessibility`, `naming`, `licensing`, `claims`,
  `processes` to match craft-contrib's set.
- [ ] **Shared Rust CI** — a reusable `rust-ci.yml` in `0-common-actions` (clippy `-D warnings`, test, the
  RLS integration tier against a Postgres service); apps call it instead of their own `ci.yml`
  (craft-common-actions parity).
- [ ] **`zero-authz` + `zero-http`** — extract the ReBAC check layer and the Axum/error/OpenAPI/migration
  scaffolding into `0-libs`.
- [ ] **`0-i18n`** — English-keyed translation catalogs; wire one app, one catalog file per language
  (craft-i18n parity).
- [ ] **Layering enforcement** — a build-time crate-layer check (the engine/core never depends on the HTTP
  or UI layer), like `cargo xtask layers`.
- [ ] **Extend the command registry** to epics/sprints/programmes; derive MCP write scope from an API
  token's grants rather than a request header.
- [ ] **care0** adopts `zero-auth` (and `zero-tenant` once it suits) à la carte — no mandate.

A checked item links to the PR that landed it in the commit history.
