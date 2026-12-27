# UI & frontend standard

The 0 suite is several products that must read and behave as **one product**. The shared frontend substrate
makes that true, the same way `0-libs` does for the backend. This standard is the frontend half of the
`core.md` "Shared code" rule.

## The shared kit is not optional

1. **Everything feasible in a product UI goes through the shared kit** — `@forkable-co/ui` for components and
   `@forkable-co/tokens` for the design tokens (colour, spacing, type, elevation; light + dark), from
   [`0-ui`](https://github.com/forkable-co/0-ui). This includes **buttons, inputs and fields, selects,
   dialogs, menus, tabs, spinners, chips, lists/tables, breadcrumbs, cards, the suite header/app switcher —
   and icons**. Do not hand-roll a primitive the kit provides or should provide.

2. **If the kit lacks it, add it to the kit — don't hand-roll it in the app.** A missing component or icon is
   a `0-ui` PR (then a release, then the app bumps the dep and uses it), not an inline reimplementation in one
   app. Reimplementing a button, list, breadcrumb, card or icon inside an app is a defect: it drifts from the
   suite and duplicates maintenance. Retrofit existing hand-rolled UI onto the kit when you next touch it.

3. **Icons come from the kit.** `@forkable-co/ui` provides the suite icon set; apps import icons from it
   rather than embedding inline SVGs. The kit's icon set is built on a permissive, MPL-compatible open set
   (e.g. **Lucide** / `lucide-react`, ISC) unless a `forkable-co` set supersedes it; adding or wrapping an
   icon is a `0-ui` change, not an app one.

## What an app may still own

4. **Genuinely app-specific composition only** — a screen's particular arrangement of kit components, and
   wiring to that app's data. Even then, any bespoke styling uses the **token variables**
   (`@forkable-co/tokens`), never hard-coded colours/spacing, so theming and brand stay consistent. An app's
   brand layer overrides only the token contract's BRAND group.

## Consuming and extending

5. **Pin the kit like any shared dependency** (`versioning.md`): the app depends on a released
   `@forkable-co/ui` / `@forkable-co/tokens` version; a kit bump is its own PR. New shared components land in
   `0-ui` first and are released there; apps adopt deliberately.

6. **Accessibility is the kit's job and the app's** (`accessibility.md`): kit components ship accessible
   (keyboard, roles, focus, contrast in both themes); an app must not undermine that with bespoke markup.
