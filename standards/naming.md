# Naming standard

Consistent names make the suite legible and keep the shared tooling (render, CI, pinning) working.

1. **Repos.** Platform repos are `0-<thing>` (`0-contrib`, `0-libs`, `0-common-actions`, `0-app-template`,
   `0-i18n`). Apps are `<name>0` (`plan0`, `care0`, `type0`).
2. **Shared crates.** Live in `0-libs` and are named `zero-<area>` (a Rust crate/lib name can't start with a
   digit), lib name `zero_<area>` — `zero-tenant`, `zero-auth`, `zero-command`. App crates are
   `<app>-<area>` and never depended on by another app.
3. **Branches.** `feat/`, `fix/`, `chore/`, `docs/`, `refactor/` + a short kebab description.
4. **Commits.** Conventional Commits; subject ≤ 72 chars, imperative mood.
5. **Commands.** Registry ids are `area.verb`, lower-case, dot-separated: `card.create`, `sprint.complete`.
6. **Routes.** Versioned under `/v1/`; collections plural (`/v1/cards`), nested under their parent where it
   scopes them (`/v1/spaces/{id}/cards`).
7. **DB.** Tables and columns are `snake_case`; every tenant table carries `tenant_id`. Migrations are
   zero-padded and ordered: `NNNN_short_description.sql`.
8. **Env vars.** `SCREAMING_SNAKE_CASE`, app-prefixed where ambiguous. Secrets never have defaults.
