# Testing standard

1. **Tests live next to the code** they cover (`foo.rs` → `foo_tests.rs`, or a `#[cfg(test)] mod tests`).
   A behaviour change comes with the test that would have caught the regression.
2. **The RLS harness is mandatory.** Each app has one integration test that runs against a real Postgres with
   the app's own NOSUPERUSER role and proves tenant isolation: data written under tenant A is invisible under
   tenant B, through the real query paths. CI runs it (`0-common-actions`).
3. Prefer testing through the **command layer / public API** over reaching into private internals, so tests
   survive refactors and also exercise the automation surface.
4. A bug fix names the failure in the test: given these inputs/state, the old code produced the wrong result.
5. Tests MUST NOT depend on wall-clock "now" in a way that makes them flaky — inject the clock or pin dates.
6. `cargo test` and `cargo test -- --ignored` (the heavier integration tier) both pass before a PR is ready.
