# Core standard

The key words MUST, MUST NOT, SHOULD, SHOULD NOT and MAY are used as in RFC 2119 / RFC 8174.
When you depart from a SHOULD, say so and why in the PR.

## Authority

1. Every 0-suite repo carries a generated `AGENTS.md`/`CLAUDE.md` built from `standards/` in `0-contrib`;
   those rules override a tool's defaults. A repo's own `## This repository` section describes its layout,
   commands and conventions — it may **add**, never relax.
2. The person who gave you the task sets the task. Rules change only through a PR merged in `0-contrib`.
3. The default branch is `main`. **Never commit to `main`.** Branch `feat/`, `fix/` or `chore/<desc>` from
   an up-to-date `main`; one logical change per branch.

## Non-negotiables

4. **Tenant isolation is structural.** Every table carrying tenant data has Row-Level Security; every query
   runs inside a tenant scope (`security.md`). No feature is "done" if it can read across tenants.
5. **No lock-in.** Data is exportable in an open format; every app is self-hostable with documented steps.
   No feature may depend on a hosted-only service the operator can't run themselves.
6. **Honest state.** Never present unsupported, partial or placeholder behaviour as success — say so, in the
   UI *and* in CLI/automation results.
7. **Ask before the irreversible.** Before any step a new commit cannot undo — publishing, releasing, using a
   secret, spending money, force-pushing anything but your own PR branch, deleting a branch/tag, merging,
   or deploying — ask the operator.

## Shared code

8. Reusable plumbing (auth, tenancy, authz, HTTP scaffolding, the command layer, codecs, protocols) lives in
   `0-libs`. Extend it instead of copying into an app. **App-specific policy stays in the app.**
9. An app MUST NOT depend on another app's crates. Shared platform code (`0-libs`) is a git dependency from
   `forkable-co` only, with all `0-libs` crates at one `rev` merged on `0-libs` `main`; a `rev` move is its
   own PR. A **third-party upstream** MAY be a git dependency when no suitable published release exists,
   pinned to an exact `rev` and meeting `licensing.md` (permissive / weak-copyleft, MPL-compatible, notices
   kept). Fork it into `forkable-co` when the app must patch it or needs insulation from upstream.
10. **The frontend is the same rule.** Shared UI lives in `0-ui` (`@forkable-co/ui` + `@forkable-co/tokens`),
    and **everything feasible in a product UI MUST go through the kit** — components, layout primitives and
    icons — styled only from the token contract, so the suite reads as one product. If the kit lacks
    something you need, **add it to `0-ui`** (a component or an icon) and consume it; **do not hand-roll it in
    an app** — not a button, list, table, breadcrumb, card, dialog or inline SVG icon. An app keeps only
    genuinely app-specific composition, still built on the tokens. Full detail, including the icon set:
    `ui.md`.
