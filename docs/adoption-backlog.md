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
- [x] **Shared Rust CI** — reusable `rust-ci.yml` + `web-ci.yml` in `0-common-actions`; plan0's `ci.yml` now
  just `uses:` them (craft-common-actions parity).
- [x] **`zero-http` (seed)** — plan0's `AppError` extracted to a shared crate (clean HTTP error contract);
  plan0 re-exports it. OpenAPI/migration scaffolding still to add.
- [~] **Extend the command registry** — cards ✅ and epics ✅ route through the registry + MCP as
  single-writer. **Next (mechanical, same pattern):** sprints and programmes CRUD. Then the complex ops
  (complete-sprint, burndown, roadmap) and token-grant-derived write scope (instead of the `X-MCP-Scope`
  header).

### Deferred — need design, not just mechanical work

- [ ] **`zero-authz`** — the ReBAC *engine* is generic, but plan0's check encodes plan0's **policy**
  (`ObjType::Page | Space` inheritance, the private-override rules). A real extraction must parameterise the
  object-type/permission policy first; doing it as a verbatim move would be over-sharing. **Design needed.**
- [ ] **`0-i18n`** — English-keyed translation catalogs (craft-i18n parity). A real feature: a frontend i18n
  runtime + a catalog format + string extraction. Scope before building.
- [ ] **Layering enforcement** — a build-time crate-layer check applies to the *multi-crate* apps (type0,
  care0), not plan0's single `server` crate. Pair it with any future plan0 crate split.
- [ ] **care0** adopts `zero-auth` (and `zero-tenant` once it suits) à la carte — no mandate. care0 is a
  regulated ~44-crate platform; adopt carefully, in daylight, not in bulk.

A checked item links to the PR that landed it; `[~]` is in progress.
