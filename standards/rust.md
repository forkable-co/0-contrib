# Rust house rules

1. **Non-test code MUST NOT panic.** No `unwrap`, `expect`, `panic!`, `todo!`, `unimplemented!`, array
   indexing that can go out of bounds, or integer division that can divide by zero in shipped paths. Return a
   typed error. Tests may panic freely.
2. **`unsafe` is confined.** It belongs only in modules the repo's `## This repository` names, and every block
   carries a `// SAFETY:` comment. Elsewhere, `#![forbid(unsafe_code)]`.
3. **Fix the code a lint reports — don't silence it.** `#[allow(...)]` and lint-config edits are not how you
   pass CI. `cargo clippy --all-targets -- -D warnings` is a gate (`0-common-actions`).
4. **Edition 2024**, one `rust-version` per app, and shared dependency versions declared once in the
   workspace `[workspace.dependencies]`.
5. **Layering.** The domain/engine core MUST NOT depend on the HTTP or UI layer. Keep mutation logic callable
   without a web request (see the command layer) so the CLI and the automation surface can reach it.
6. **SQL.** Queries run inside a tenant transaction (`zero-tenant::begin_tenant`). Bind every value; never
   format user input into SQL. Dates are stored as `date`/`timestamptz` and read back explicitly.
7. **Errors.** One app-level error type that maps cleanly to HTTP status and to a CLI/automation result; a
   library crate in `0-libs` exposes its own error, not the app's.
