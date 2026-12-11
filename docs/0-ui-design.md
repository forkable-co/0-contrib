# 0-ui design — a shared frontend substrate for the 0 suite

**Status:** proposed · **Date:** 2026-12-11 · **Scope:** the family's web frontends

The backend half of the platform is already shared ([`0-libs`](https://github.com/forkable-co/0-libs)
crates, pinned by rev; standards in this repo). The frontends are not: each app grew its own UI
organically, and with a very small team that is unsustainable. This doc records the plan to give the suite a
shared frontend substrate — the same "shared substrate, not policy" bargain as `0-libs`, applied to UI.

It is a design record, not a standard. The enforceable rules it leans on already live in
[`standards/accessibility.md`](../standards/accessibility.md) and
[`standards/time-and-i18n.md`](../standards/time-and-i18n.md).

## 1. Why now

Across the suite we are re-solving the same frontend problems per app: dropdowns, date pickers, popovers,
focus management, keyboard nav, light/dark theming, the look and feel. Each solution is a separate
maintenance surface and a separate chance to ship a janky or inaccessible control. A small team cannot
afford four divergent UI codebases. The apps arose organically; this is the moment to set a sustainable,
modular foundation before there are more of them.

## 2. Verified frontend inventory

As of 2026-12-11 (checked against each repo's tree, not assumed):

| App | Stack | Shape |
|---|---|---|
| **plan0** | **React 19 + Vite + TypeScript** | the only build-step SPA (`web/src/*.tsx`) |
| **type0** | vanilla HTML/CSS/JS, no build | 3 surfaces (`crates/type0-server/web/` agent dashboard + status page, `assets/sdk.js` embeddable widget); token-less; a redesign is already queued (`type0/docs/ui-redesign-handoff.md`) |
| **care0** | vanilla HTML/CSS/JS, no build | real multi-page app (`crates/api/ui/`: chat, whānau, provider, NHI lookup, link-device), own fonts, vendored libs; distinct playful identity |
| **data0** | vanilla, server-templated | omnibox data console (`ui/`); already has a `{{THEME_TOKENS}}` injection seam |
| diaswarm | vanilla static `site/` | marketing, not an app |
| kariz | — | CLI / MCP tool, no frontend |

Four real app frontends. **plan0 is the only React one; the other three are vanilla, no-build, served from
Rust.** data0 already anticipates token-based theming.

## 3. Decisions

### D1 — Standardize app surfaces on React, built on headless primitives

App UIs converge on **React**, and shared components are built on a **headless primitive library** — the
shortlist is **Base UI**, **React Aria**, or **Radix UI**, chosen when `@0/ui` is stood up (§6) — rather than
a styled framework.

The expensive, bug-prone parts — popover positioning, focus management, keyboard nav, ARIA, a date-picker
calendar — are solved once by the primitive library and satisfy `standards/accessibility.md` by
construction. The *look* stays ours.

**Rejected: a styled framework (Ant Design, Mantine).** Its value is hundreds of pre-skinned widgets, which
is mostly wasted when every surface is re-skinned to a bespoke per-app identity; it is a heavy dependency
with its own theming engine (CSS-in-JS / token model) — lock-in that cuts against the lean, sovereign,
forkable ethos; and its house style fights plan0's and care0's custom identities. We take the *mechanics*
from a library and keep the *styling* as our own token-driven CSS.

### D2 — Two packages: `@0/tokens` and `@0/ui`

- **`@0/tokens`** — the CSS custom-property contract: the documented list of `--surface`/`--ink`/`--accent`/
  `--r-*`/… names, with light + dark defaults and a per-app `:root` skin block. Plain CSS variables, so it is
  **framework-agnostic** — consumable by the vanilla apps today, no React required.
- **`@0/ui`** — React components (Select, DatePicker, Icon, toasts, buttons, …) on the chosen primitives,
  styled **with the tokens, not CSS-in-JS**. No brand decisions baked into a component; identity lives
  entirely in the token skin.

Splitting them is what lets care0/data0/type0 benefit from shared *theming* before (or without) adopting
React components.

### D3 — Governance mirrors `0-libs`

A new **public** repo **`forkable-co/0-ui`**, sibling to `0-libs`: publishes `@0/tokens` and `@0/ui` to
GitHub Packages, **pinned by rev per app** (a bump is its own PR). Infra repo public; apps stay private —
the same split and the same reason as `0-libs` (so private-app CI can resolve it on the Free tier).

### D4 — Extraction discipline: tokens first, components on the second consumer

Same rule as the i18n runtime (extract to a shared package only when a real second consumer exists):

- **`@0/tokens` ships first** — it already has ≥2 consumers (data0's `{{THEME_TOKENS}}`, type0's redesign),
  so extracting it is not speculative.
- **`@0/ui` stays inside plan0 until the second React app lands** (type0's migration). Pulling a component
  API out against a sample size of one bakes plan0's internals into a "shared" package with a worse import
  path. plan0's `web/src/ui.tsx` (`Select` + `DatePicker`, already token-driven and app-neutral) is the
  proof-of-concept the eventual package is lifted from.

### D5 — The embeddable widget is a deliberate exception

type0's widget (`sdk.js`, injected into third-party sites) stays tiny and zero-runtime — vanilla, Preact, or
a web component. Shipping a React runtime into someone else's page is the wrong trade. The widget consumes
`@0/tokens` for visual consistency but not `@0/ui`.

## 4. Rollout (cheap → committed)

1. **Tokens + leak paydown (now).** Extract `@0/tokens` from plan0's `styles.css`; fold plan0's remaining
   hard-coded colors into named tokens — the status/priority dot hex in `board.tsx`/`roadmap.tsx` and the
   calendar selected-day `#fff` in `styles.css` — so the token contract is complete. Wire data0 and the
   type0 redesign to the token names (vanilla, no React).
2. **`@0/ui` stand-up.** Create the package with plan0 as first consumer; move Select/DatePicker/Icon/toasts
   onto the chosen primitive library. Pick Radix vs React Aria here.
3. **First migration: type0.** Its queued redesign — three surfaces that currently "share nothing" — becomes
   the first React + `@0/ui` adoption, and the second consumer that validates the component API.
4. **care0 last, in daylight.** A regulated ~44-crate platform; migrate carefully and deliberately, never in
   bulk — consistent with the backlog's care0 caution.

## 5. Non-goals (for now)

- Not rewriting care0's or data0's frontend ahead of a reason to touch it.
- Not a styled component framework; not CSS-in-JS.
- Not a full type scale — a `--font-sans`/`--font-mono` pair plus "apps self-host fonts" is enough until a
  second app needs a different scale.
- Not a monorepo spanning the app repos; packages are pinned deps, same as `0-libs`.
- Not forcing React on the embeddable widget (D5).

## 6. Open questions

- **Primitive library** — decided at step 2, against the first real component set. Shortlist, current lean
  first:
  - **Base UI** (`@base-ui/react`) — stable 1.0 since Dec 2025, monthly releases; from the Material UI /
    Radix / Floating UI creators; component-level ergonomics with Floating UI positioning built in. The
    front-runner, and effectively Radix's successor. Youngest, so the API is still settling.
  - **React Aria** (Adobe) — the most rigorous a11y and the best internationalized date/calendar + locale
    handling (relevant given `standards/time-and-i18n.md` and our DatePicker); hooks-based, so more
    boilerplate. Pick it if we expect locale/date-heavy UI.
  - **Radix UI** — mature and battle-tested (shadcn's base), but its maintenance cadence has been uneven and
    much of its talent moved to Base UI; the weakest bet for a *new* foundation.
- **Status/priority colors:** become themeable tokens, or documented as intentionally theme-fixed (semantic
  colors that should read the same across skins)? Decide during step 1.
- **Registry:** GitHub Packages (mirrors the private-app-on-Free-tier constraints) vs npm public.
