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
- [x] **Extend the command registry** — cards, epics, sprints and programmes all route through the registry
  + MCP as single-writer, exposed at `POST /v1/mcp`. Write capability is **derived from the API token's
  scope** (plan0 #59), not a client-supplied header — a read-only token can't mutate over MCP or REST.
  **Remaining follow-up (tracked, not blocking):** the complex ops (complete-sprint, burndown, roadmap).
- [x] **`zero-authz`** — ReBAC engine extracted with policy *parameterised*, not baked in. The engine
  (relationship walk, group resolution, cycle guards, tenant isolation) lives in `0-libs`; each app supplies
  a `Policy` trait impl — object types as strings, inheritance, and context-dependent rules via named boolean
  `Attrs`. plan0's private-override is now one guarded arm of its `Plan0Policy`, not a special case in the
  engine. plan0's 13 original engine tests are the crate's behavioural spec; plan0 adopted it with no
  behaviour change. Design + decisions: `0-libs/docs/zero-authz-design.md`.
- [x] **`0-i18n` (v1)** — frontend localization for plan0. Keeps craft-i18n's TSV catalog format verbatim
  (English-keyed; `@plural`/`@id`/`@msg`; placeholder/`…`/escape parity; region→base→English fallback) but
  ships a **TypeScript** runtime (`t`/`tc`/`tn`, `Intl.PluralRules`), not craft's Rust one, since plan0's UI
  is React. Catalogs + runtime live in plan0 (`web/`); extract to a shared package only when a 2nd TS app
  exists. A catalog compiler/validator gates `pnpm build`; each locale is a code-split chunk. French seed.
  Design + impl: plan0 #61, #62.
- [~] **`0-ui` (shared frontend substrate)** — share the frontend the way `0-libs` shares the backend: a
  public `0-ui` repo publishing `@0/tokens` (framework-agnostic CSS-variable contract) + `@0/ui` (React
  components on headless primitives — Base UI / React Aria / Radix, styled with the tokens, not a styled
  framework). App surfaces standardize on React; type0's embeddable widget stays zero-runtime. **Tokens
  first** (real consumers now: data0's `{{THEME_TOKENS}}`, type0's redesign); `@0/ui` stays in plan0 until
  type0's migration is the 2nd consumer. Design + decisions: `docs/0-ui-design.md`. **Done:** `0-ui` repo
  stood up (public, MPL-2.0) with **`@0/tokens` v0.1** — a 34-token CSS-variable contract (light + dark,
  light/dark-parity CI gate); plan0 #64 (colour-token paydown) then plan0 #65 (plan0 consumes `@0/tokens` as
  the first consumer, via git-dep-by-rev — validates the path). **Next:** wire a vanilla consumer (data0
  `{{THEME_TOKENS}}` / type0), then stand up `@0/ui` when type0's redesign is the 2nd React consumer.

### Deferred — need design, not just mechanical work
- [ ] **Layering enforcement** — a build-time crate-layer check applies to the *multi-crate* apps (type0,
  care0), not plan0's single `server` crate. Pair it with any future plan0 crate split.
- [ ] **care0** adopts `zero-auth` (and `zero-tenant` once it suits) à la carte — no mandate. care0 is a
  regulated ~44-crate platform; adopt carefully, in daylight, not in bulk.

A checked item links to the PR that landed it; `[~]` is in progress.
