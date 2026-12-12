# Storytold-model adoption backlog

Tracking the shift of the 0 suite toward the structure of the open-source
[ArtCraft / Craft](https://github.com/storytold) org (craft-contrib, craft-libs, craft-common-actions,
craft-i18n, app template, layering checks). Most-valuable first.

- [x] **Platform bootstrap** — `0-contrib` (standards + `AGENTS.md` render), `0-libs`
  (`zero-tenant`/`zero-auth`), `0-common-actions` (`check-agents` drift gate + `bump-agents`),
  `0-app-template`.
- [x] **Adopt in the lightweight apps** — the lightweight apps consume `zero-auth` (and the React app
  `zero-tenant`), pinned by one rev.
- [x] **Suite-wide sqlx 0.9** alignment so `zero-tenant` is shareable.
- [x] **Command layer + MCP** — `zero-command` (registry + MCP surface); an app's writes route through it as
  single-writer, exposed at `POST /v1/mcp`.
- [x] **Standards parity** — add `accessibility`, `naming`, `licensing`, `claims`, `processes` to match
  craft-contrib's set.
- [x] **Shared Rust CI** — reusable `rust-ci.yml` + `web-ci.yml` in `0-common-actions`; an app's `ci.yml` now
  just `uses:` them (craft-common-actions parity).
- [x] **`zero-http` (seed)** — an app's `AppError` extracted to a shared crate (clean HTTP error contract);
  the app re-exports it. OpenAPI/migration scaffolding still to add.
- [x] **Extend the command registry** — cards, epics, sprints and programmes all route through the registry
  + MCP as single-writer, exposed at `POST /v1/mcp`. Write capability is **derived from the API token's
  scope**, not a client-supplied header — a read-only token can't mutate over MCP or REST.
  **Remaining follow-up (tracked, not blocking):** the complex ops (complete-sprint, burndown, roadmap).
- [x] **`zero-authz`** — ReBAC engine extracted with policy *parameterised*, not baked in. The engine
  (relationship walk, group resolution, cycle guards, tenant isolation) lives in `0-libs`; each app supplies
  a `Policy` trait impl — object types as strings, inheritance, and context-dependent rules via named boolean
  `Attrs`. The adopting app's private-override is now one guarded arm of its own policy, not a special case in
  the engine. The app's original engine tests are the crate's behavioural spec; the app adopted it with no
  behaviour change. Design + decisions: `0-libs/docs/zero-authz-design.md`.
- [x] **`0-i18n` (v1)** — frontend localization for the React app. Keeps craft-i18n's TSV catalog format
  verbatim (English-keyed; `@plural`/`@id`/`@msg`; placeholder/`…`/escape parity; region→base→English
  fallback) but ships a **TypeScript** runtime (`t`/`tc`/`tn`, `Intl.PluralRules`), not craft's Rust one,
  since the app's UI is React. Catalogs + runtime live in the app (`web/`); extract to a shared package only
  when a 2nd TS app exists. A catalog compiler/validator gates `pnpm build`; each locale is a code-split
  chunk. French seed.
- [~] **`0-ui` (shared frontend substrate)** — share the frontend the way `0-libs` shares the backend: a
  public `0-ui` repo publishing `@0/tokens` (framework-agnostic CSS-variable contract) + `@0/ui` (React
  components on headless primitives — Base UI / React Aria / Radix, styled with the tokens, not a styled
  framework). App surfaces standardize on React; the embeddable widget stays zero-runtime. **Tokens first**
  (real consumers now among the vanilla apps); `@0/ui` stays in the React app until a second React app is the
  2nd consumer. Design + decisions: `docs/0-ui-design.md`. **Done:** `0-ui` repo stood up (public, MPL-2.0)
  with **`@0/tokens`** — a CSS-variable contract (light + dark, light/dark-parity CI gate); colour-token
  paydown, then the React app consumes `@0/tokens` as the first consumer via git-dep-by-rev (validates the
  path). **Next:** wire a vanilla consumer, then stand up `@0/ui` when a second React app is the 2nd consumer.

### Deferred — need design, not just mechanical work
- [ ] **Layering enforcement** — a build-time crate-layer check applies to the *multi-crate* apps, not a
  single-`server`-crate app. Pair it with any future crate split.
- [ ] **The largest app** adopts `zero-auth` (and `zero-tenant` once it suits) à la carte — no mandate. It is
  a large, regulated multi-crate platform; adopt carefully, in daylight, not in bulk.

`[~]` is in progress.
