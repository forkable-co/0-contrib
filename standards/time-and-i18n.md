# Time & internationalisation

## Time

1. Calendar math uses `chrono`; code MUST NOT hand-roll calendar or UTC arithmetic.
2. Dates with no time-of-day are stored as Postgres `date` and read back as an explicit `YYYY-MM-DD` string
   (or a typed date), never as a timezone-shifted timestamp. Timestamps are `timestamptz`, stored in UTC.
3. Convert relative dates ("next Friday") to absolute at the boundary; never persist a relative date.
4. Format for display in the viewer's locale/timezone at the edge, not in the core.

## Internationalisation

5. User-facing text goes through the translation system with **English as the key**. No bare human-readable
   string literals in feature code paths that reach the UI.
6. A feature PR adds the **English** entry only. Translations are contributed separately and MUST NOT block a
   PR or a release; a missing translation falls back to English.
7. Adding a language SHOULD be one catalog file, not a code change.

### Frontend (web)

8. **Runtime & wiring.** A web app routes all user-facing strings through the shared i18n runtime
   (`@0/i18n` from `0-ui`) via its own `src/i18n` (the `t`/`tc`/`tn` API + a `LocaleProvider`), with catalogs
   embedded at build time from the **0-i18n** repo (`scripts/i18n-build.mjs`, the source pinned by
   `.0-i18n-ref`). The catalog DATA lives in 0-i18n (`locales/<lang>/<app>.tsv`), never in the app.
9. **Translate at the render site; keep keys as data.** Module-level label tables (a ribbon layout, a
   `Select`'s option array, status/priority maps) keep their English text as the **key** and are wrapped with
   `t()` where they are rendered — not in the data declaration (a top-level `t()` call would freeze at the
   English default before a catalog loads). Identifiers, enum tokens, filenames, and engine/API data are
   never translated.
10. **Enforced, not aspirational.** Each SPA ships an **`i18n-lint`** check (a TS-AST gate) wired into
    `typecheck`/CI that **fails the build** on a bare JSX-text node, or a string-literal
    `aria-label`/`placeholder`/`title`/`label` attribute, that is not routed through `t()`. This
    operationalises rule 5 — new un-translated strings cannot merge. A genuinely non-translatable literal
    (e.g. a brand wordmark) is marked with an inline `i18n-ignore` comment.
11. **The release build MUST embed the catalogs.** `scripts/i18n-build.mjs` emits a locale only when handed a
    0-i18n checkout via `ZERO_I18N_DIR` (or, in dev, a sibling `../0-i18n`); with none it silently produces an
    **English-only** bundle. The image build is where this is enforced: the Dockerfile's web stage clones
    0-i18n at `.0-i18n-ref` into `ZERO_I18N_DIR` *before* `pnpm build`, and sets `I18N_STRICT=1` so
    `i18n-build` **fails the build** when no catalog source is present — a release can never silently ship
    English-only, and the `.0-i18n-ref` pin alone (with no checkout) is inert. Local `pnpm dev`/`build` leave
    `I18N_STRICT` unset and stay English-only without a checkout.
    ```dockerfile
    RUN git clone --quiet https://github.com/forkable-co/0-i18n /0-i18n \
     && git -C /0-i18n checkout --quiet "$(cat .0-i18n-ref)"
    ENV ZERO_I18N_DIR=/0-i18n I18N_STRICT=1
    ```
12. **New apps adopt all of this from the start.** The i18n wiring, the `i18n-lint` gate, and the
    catalog-embed build step are part of a web app's baseline, not a later retrofit.
