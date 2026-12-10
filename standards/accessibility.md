# Accessibility standard

The 0 suite serves health and social-sector NGOs; their staff and the people they serve include disabled
users and assistive-technology users. Accessibility is a correctness requirement, not a polish item.

1. **WCAG 2.2 AA** is the baseline for every user-facing surface. Text and meaningful UI meet AA contrast in
   both light and dark themes.
2. **Keyboard.** Every interaction works from the keyboard alone: visible focus, a logical tab order, no
   keyboard traps, and `Escape` closes overlays. Don't ship a control reachable only by pointer.
3. **Semantics.** Use native elements (`button`, `a`, `label`, `input`, headings, lists) before ARIA. When
   ARIA is needed, give names, roles, values and states; keep them in sync with what's on screen.
4. **Forms.** Every field has a programmatic label; errors are announced and tied to their field, not colour
   alone.
5. **Motion.** Honour `prefers-reduced-motion`; no essential information is conveyed by motion or colour only.
6. **Images & icons.** Meaningful images have alt text; decorative ones are hidden from assistive tech.
7. **Check it.** A feature PR that adds UI states how it was checked for keyboard + a screen reader (even
   briefly). Automated checks catch contrast and roles; they don't replace a keyboard pass.
