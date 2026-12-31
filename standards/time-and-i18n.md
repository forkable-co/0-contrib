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
   (`@0/i18n` from `0-ui`) via its own `src/i18n` (the `t`/`tc`/`tn` API + a `LocaleProvider`). The catalog
   DATA lives in the **0-i18n** repo (`locales/<lang>/<app>.tsv`), never in the app, and reaches the SPA in
   one of two ways: **central serving** (the suite default — rule 11) or **embedded at build** (the
   standalone/CDN fallback — `scripts/i18n-build.mjs` reads a 0-i18n checkout via `ZERO_I18N_DIR`, pinned by
   `.0-i18n-ref`, and code-splits one chunk per locale into the bundle). The runtime prefers a served index
   when present and falls back to the bundled one, so the same `src/i18n` supports both modes unchanged.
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
11. **The suite serves catalogs; it does not bake them into app images (central serving).** An app image
    MUST NOT embed catalogs — it builds English-only. Catalog data ships as one versioned **catalog image**
    (`ghcr.io/forkable-co/0-i18n:<tag>`: the `locales/` data + `tools/i18n-serve.mjs`). Each app chart runs
    that image as an **init-container** that extracts the install's enabled locales into a volume, which the
    app server serves at `<base>/i18n/<locale>.json` (+ `locales.json`, injected as
    `window.__SUITE_LOCALES_INDEX__`); the runtime fetches each catalog lazily, English is the key and a
    missing one falls back to English. This is what makes the install turnkey and scalable: the operator
    ticks a few languages in one place and every app offers exactly those, image size is independent of the
    catalog count, and adding a locale is a value flip + a tag bump — never an app rebuild. The chart drives
    it from two globals:
    ```yaml
    global:
      i18n:
        ref: v0.1.0        # the 0-i18n catalog image tag (central serving is OFF when unset)
        locales: [en, mi]  # the enabled set; omit for every locale the image carries
    ```
    **Airgap:** mirror the single catalog image to the internal registry like any other — the init-container
    needs no network at install (it never clones the repo). Rule 8's *embedded* mode (a build-time
    `ZERO_I18N_DIR` clone) remains available for a standalone/CDN deploy that has no server to serve a volume,
    but it is NOT the suite path and MUST NOT be wired into a suite release image.
12. **New apps adopt all of this from the start.** The i18n wiring, the `i18n-lint` gate, and central serving
    (the chart init-container + `/i18n` serving route + a catalogs-free image) are part of a web app's
    baseline, not a later retrofit.
