# UI-only automotive redesign
Confirmed reference: November29 automotive collage (white entry with curved road
corners, near-black/navy desktop navigation, red highlights, compact sans text,
light rectangular vehicle cards). User authorizes implementation; mobile stays
four tabs, with no desktop sidebar/admin/fleet features. Initialwrongreference
superseded. No extra approval gate; this is execution of the supplied design.

1. Baseline: complete existing running session11617 (analysis clean; full288pending).
2. Theme/shared presentation: explicit navy0D1720/111827, redE51C0D, white/F5F6F7,
text111827/64748B and D1D5DB borders. Dark mode adapts neutrals without losing
contrast. Central typography,6px corners, thin borders, restrained elevation.
Buttons/inputs retain >=48px targets and text scaling. Dark bottom nav, light
selection/red label, accessible inactivewhite. Theme appbars/cards/dialogs/lists/
chips/menus/progress so all features inherit. Reuse actual branding if found;
otherwise preserve text branding, no fabricated official logo or photo assets.
3. Entry/shared widgets: subtle code-drawn road corner decoration excluded from
semantics/hit testing, visible mobile text brand; compact controlled spacing.
Shared vehicle illustration retains existing data and placeholder, neutral surface.
No handler/state/route/repository/validator/model changes. No new dependencies.
4. Verify: focused contrast/theme/touch target/scaled layout proofs; capture
representative entry/dashboard/detail/dark mobile PNGs under ignored .dart_tool
and inspect actual rendered result. Keep all288 behavior assertions. Run format,
analysis/fulltests/build; review diff for forbidden logic. No branch/commit work.
5. Save UI_REDESIGN_REPORT.md and final progress: actual files/palette/tests/build,
visual limitations (no supplied separate logo/highres vehicle assets), owner
Android light/dark/keyboard/large-text/Back/demo/notifications/GPS visual checklist.
