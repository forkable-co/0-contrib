# 0-ui design — a shared frontend substrate for the 0 suite

**Status:** proposed · **Date:** 2026-12-11 · **Scope:** the suite's web frontends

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
afford several divergent UI codebases. The apps arose organically; this is the moment to set a sustainable,
modular foundation before there are more of them.

## 2. Frontend inventory

The suite's web frontends fall into a few shapes:

- **One build-step SPA** — React 19 + Vite + TypeScript. The only app with a build step; the eventual home
  of the shared component set.
- **Several vanilla, no-build apps** — plain HTML/CSS/JS served from Rust. These range from a single console
  surface to a multi-page app, each with its own identity and fonts. One is server-templated and already has a
  theme-token injection seam.
- **One embeddable widget** — injected into third-party sites; must stay tiny and zero-runtime.
- **CLI / MCP tools** — no frontend.

So: one React app, a handful of vanilla apps, and a widget with special constraints. Token-based theming is
already anticipated by at least one vanilla app.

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
forkable ethos; and its house style fights the apps' custom identities. We take the *mechanics* from a
library and keep the *styling* as our own token-driven CSS.

### D2 — Two packages: `@0/tokens` and `@0/ui`

- **`@0/tokens`** — the CSS custom-property contract: the documented list of `--surface`/`--ink`/`--accent`/
  `--r-*`/… names, with light + dark defaults and a per-app `:root` skin block. Plain CSS variables, so it is
  **framework-agnostic** — consumable by the vanilla apps today, no React required.
- **`@0/ui`** — React components (Select, DatePicker, Icon, toasts, buttons, …) on the chosen primitives,
  styled **with the tokens, not CSS-in-JS**. No brand decisions baked into a component; identity lives
  entirely in the token skin.

Splitting them is what lets the vanilla apps benefit from shared *theming* before (or without) adopting
React components.

### D3 — Governance mirrors `0-libs`

A **public** repo **`forkable-co/0-ui`**, sibling to `0-libs`: publishes `@0/tokens` and `@0/ui`, **pinned by
rev per app** (a bump is its own PR). Infra repo public; apps stay private — the same split and the same
reason as `0-libs` (so private-app CI can resolve it on the Free tier).

### D4 — Extraction discipline: tokens first, components on the second consumer

Same rule as the i18n runtime (extract to a shared package only when a real second consumer exists):

- **`@0/tokens` ships first** — it already has more than one consumer among the vanilla apps, so extracting it
  is not speculative.
- **`@0/ui` stays inside the React app until a second React app lands.** Pulling a component API out against a
  sample size of one bakes one app's internals into a "shared" package with a worse import path. The React
  app's existing `Select` + `DatePicker` (already token-driven and app-neutral) are the proof-of-concept the
  eventual package is lifted from.

### D5 — The embeddable widget is a deliberate exception

The embeddable widget (injected into third-party sites) stays tiny and zero-runtime — vanilla, Preact, or a
web component. Shipping a React runtime into someone else's page is the wrong trade. The widget consumes
`@0/tokens` for visual consistency but not `@0/ui`.

## 4. Rollout (cheap → committed)

1. **Tokens + leak paydown (now).** Extract `@0/tokens` from the React app's styles; fold the remaining
   hard-coded colours into named tokens so the token contract is complete. Wire the vanilla apps to the token
   names (no React).
2. **`@0/ui` stand-up.** Create the package with the React app as first consumer; move
   Select/DatePicker/Icon/toasts onto the chosen primitive library. Pick the primitive library here.
3. **First migration: the second React app.** A queued redesign becomes the first React + `@0/ui` adoption,
   and the second consumer that validates the component API.
4. **The largest app last, in daylight.** A large, regulated multi-crate platform; migrate carefully and
   deliberately, never in bulk.

## 5. Non-goals (for now)

- Not rewriting any app's frontend ahead of a reason to touch it.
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
- **Registry:** a package registry vs git-dep-by-rev (mirrors the private-app constraints).
