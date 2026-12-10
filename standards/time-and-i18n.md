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
