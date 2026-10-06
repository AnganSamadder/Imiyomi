# Progress Item Spread: readable counts at large text sizes

October 6, 2026. Supporting IDs: PROGRESS-005 and PROGRESS-018. Base: `b1bd8321`. This is a layout repair plan, not a completed visual audit.

## Reproduction and scope

Independent QA captured `PROGRESS-005-postaccept-static240-wrap-dark-axm.png` under `docs/acceptance/workload-persona-manual-2026-10-06/` on committed app `12d9fc78`. This worker inspected that existing image with `view_image`: the Apprentice radical count and All count each display `240` split into `24` and `0` at Dark/Accessibility Medium. Static source inspection found unscaled 34-point subject columns and a 42-point All column in `ProgressOverviewView`. Viewing an existing image is not manual Simulator interaction.

No new official website observation occurred in this worker. The final comparison must use the rendered official Item Spread reference in Helium through Computer Use, preserving stage ordering and radical/kanji/vocabulary/total meaning. The proposed labeled stage layout is a native large-text adaptation, not evidence of an official website layout or permission to omit information.

## Written acceptance criteria

1. Every count remains intact, including zero, three-digit workload counts and larger totals. Do not split digits, truncate, apply a smaller font or cap Dynamic Type.
2. Preserve all five SRS categories, their ordering, all four counts, the Table/Graph picker and existing graph behavior.
3. At ordinary sizes, use content-sized aligned columns. If the compact table cannot fit the available width, use a labeled vertical layout rather than compressing its numeric cells.
4. At accessibility text sizes, show each stage with explicit Radicals, Kanji, Vocabulary and All labels. Each label remains associated with its count. Let labels wrap or move above counts where needed; numbers retain their intrinsic width.
5. Preserve the complete stage accessibility label with all four values, independent of visual layout. Manually attempt VoiceOver traversal to confirm ordering and avoid duplicate announcements; record exact platform limitations rather than claiming success from modifiers alone.
6. After integration, manually inspect Light/Default, Dark/Default and Accessibility Medium on a committed build. Use high-workload nonzero counts plus zero categories, and an active mixed-category fixture. Scroll through Apprentice, Guru, Master, Enlightened and Burned. Switch Table → Graph → Table, leave/re-enter Progress and verify values and labels remain paired. Capture screenshot paths, app SHA, device/OS, fixture namespace and exact steps in the final QA packet.
7. Check the supported compact orientation and larger multi-digit counts if the fixture supports them. Confirm no horizontal clipping, digit wrapping, unwanted horizontal panning or inaccessible content. Compare final semantics again with the official rendered Item Spread reference.

## Verification boundary

This repair changes only private view layout. It adds no domain calculation or public behavioral seam, so no static-label unit test is introduced. `git diff --check` is the worker's static check. Compilation, UI behavior, Light/Dark/Dynamic Type and VoiceOver remain unverified until the integrator's committed-build manual repeat. No Xcode, Simulator or Computer Use job is authorized for this worker while the root owns that lane. No inventory promotion, shared infrastructure or fixture mutation belongs to this change.

## Technical Analysis

Fixed-width numeric columns cannot accommodate scaled glyphs. The proposed compact Grid measures content instead; an adaptive labeled stage layout supplies space when the table no longer fits. Explicit stage accessibility labels preserve the number/category relationships across both layouts. No SRS counts or post-submission projection behavior changes.
