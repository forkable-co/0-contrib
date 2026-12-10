# Pull-request standard

1. **One issue per PR.** Change nothing the fix doesn't need — except pure refactors, which are their own PR so
   a move reviews as a move. Find an unrelated bug? Open an issue, don't fold it in.
2. **Conventional Commits**, subject ≤ 72 chars: `feat: …`, `fix: …`, `chore: …`, `docs: …`, `refactor: …`.
3. Stage only files for the task — never secrets, local config or generated artifacts. Show `git status` +
   `git diff --stat` before committing.
4. **Up to date before you push.** Fetch and rebase on `main` first. Never push/merge from a stale base.
5. **Rev bumps are their own PR.** Moving an app to a new `0-libs` rev, or re-rendering `AGENTS.md` after a
   `0-contrib` change, is a separate, reviewable PR — not smuggled into a feature.
6. **CI changes are their own PR.** A feature PR SHOULD NOT edit `.github/workflows/`; workflows call
   `0-common-actions`.
7. Update docs/README when the change warrants it. A PR that adds a user-facing string adds the **English**
   key only; translations land separately.
8. Never end a PR description with a question offering mutually exclusive options — lead with a recommendation.
