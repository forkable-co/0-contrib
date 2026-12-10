# Processes standard

How the shared platform changes, versions and ships.

## Changing the standards

1. A rule changes only by a PR merged in **`0-contrib`**. After it merges, each repo re-renders its
   `AGENTS.md` (`scripts/render-agents.sh`) and advances `.0-contrib-ref` — its own PR (the `bump-agents`
   workflow opens these automatically).

## Shared crates (`0-libs`)

2. All `0-libs` crates are pinned at **one `rev`** per app; a `rev` move is its own PR
   (`pull-requests.md` rule 5). A crate bump that changes behaviour re-runs the consuming app's tests before
   the bump merges.
3. A whole-suite dependency alignment (e.g. a database-driver major) lands in `0-libs` first, then in each
   app as its own PR, lightweight apps before heavy ones.

## CI

4. Workflows call the reusable workflows in **`0-common-actions`**; an app's own `.github/workflows/` only
   wires them up. A CI change is its own PR (`pull-requests.md` rule 6).
5. `main` stays green. A required check that can't pass yet is not marked required until it can (mind the
   plan tier — required checks need GitHub Team on private repos).

## Releases

6. Versioned with semver. A release is cut from green `main`, tagged, and its notes say what changed and any
   migration steps. Releasing, tagging and deleting tags are irreversible — ask the operator first
   (`core.md` rule 7).

## New apps

7. Start from **`0-app-template`** so the app is born compliant (standards, CI, pinning). Pull shared
   plumbing from `0-libs` rather than reinventing auth, tenancy, authz or the command layer.
