# Compact Item Spread column separation

October 6, 2026. Plan only, based on canonical `21adc7c7`. Isolated branch `docs/compact-table-spacing-20261006` preserves the route-entry and earlier view-repair branches. Supporting IDs PROGRESS-005 and PROGRESS-018 remain partial for this visual defect. No source, test, inventory or runtime change is included.

Implementation follow-up: root approved the bounded candidate below. Branch `fix/compact-table-spacing-20261006`, also based on `21adc7c7`, preserves the original plan branch and adds only the proposed compact-table cell padding and Grid gap. The original plan-only statement above describes the planning checkpoint. This follow-up is implemented but unverified, and must not integrate until the current route-entry manual gate releases. No runtime or legibility pass is claimed.

## Evidence inspected

The worker opened these existing images through the local image viewer, not through Simulator interaction:

- [P7, active baseline](../confirmed-study-clock-manual-2026-10-06/simulator/PROGRESS-005-active-baseline-dark-default.png), 19:11:06 UTC.
- [P9, stale re-entry](../confirmed-study-clock-manual-2026-10-06/simulator/PROGRESS-014-active-stale-reentry-dark-default.png), 19:13:50 UTC.
- [P10, explicit refresh](../confirmed-study-clock-manual-2026-10-06/simulator/PROGRESS-014-active-explicit-refresh-dark-default.png), 19:14:13 UTC.

The independent QA [report](../confirmed-study-clock-manual-2026-10-06/README.md) identifies app `e1c42339`, the active fixture and Dark/Default appearance. P7/P9 show Apprentice 6 radicals, 4 kanji, 0 vocabulary and 10 total. P10 shows 7/4/0/11 after Refresh. Guru remains 4/8/0/12. Vocabulary and All visually crowd together as `010`, `011` or `012`; the Apprentice label also crowds its radical count. The card has unused width on its right. These are separation defects, not incorrect count arithmetic. The stale-to-refreshed transition is separately owned by the route-entry repair.

Current `ProgressOverviewView.swift` has an intrinsic-width `Grid` with 12-point horizontal spacing, trailing-aligned numeric cells and a leading-aligned Stage column. The whole compact table uses `fixedSize(horizontal: true, vertical: false)` inside `ViewThatFits`. The first cell owns each complete accessibility description; four visible numeric cells are accessibility-hidden. Accessibility text sizes use the separate labeled vertical layout. Preserve those semantic and fallback repairs.

No new website observation occurred. The recorded public Helium Item Spread comparisons establish stage/type/total relationships; a fresh post-fix comparison belongs to the future QA lease. Do not change any live widget setting to obtain it.

## Proposed minimal repair

Keep the content-sized Grid and five visible columns. Give every numeric header and numeric value the same 8-point horizontal padding, increase Grid horizontal spacing from 12 to 16 points, and add 8 points of trailing padding to the Stage header and stage-name cells. Apply padding to individual cells, not to GridRow, so the existing cell-level accessibility ownership is unchanged.

This candidate creates explicit whitespace around every number, including the Vocabulary/All boundary, and separates stage names from their radical values. It does not introduce fixed numeric widths, shrink fonts, change values, reorder columns or add an inner horizontal scroll view. Headers and values retain matching cell treatment and column alignment. Continue measuring the full padded Grid before selecting the existing expanded fallback.

These are proposed source constants, not a measured visual pass. If the padded compact table exceeds the card's content width, the labeled fallback is the correct result. Do not compress the table to force it to fit. If the candidate still fails the rendered separation criteria below, stop and review that image before adding more styling.

## Acceptance criteria for the later implementation

1. At the supported iPhone portrait width, Light/Default and Dark/Default active-fixture rows clearly read `6 | 4 | 0 | 10`, `7 | 4 | 0 | 11` and `4 | 8 | 0 | 12` as four separate values. The bars here describe separation, not literal separator characters to add. There must be at least 16 logical points of visible horizontal whitespace between neighboring numeric glyph bounds and between the longest stage label and its first count. Record any pixel measurement using the actual device scale; do not infer scale from the resized tool preview.
2. R, K, V and All remain aligned with their own values. The compact table's measured width must stay within the card's content bounds. No value overlaps the next cell, clips, wraps its digits or relies on horizontal panning. Leave normal font sizes intact.
3. Check zero rows and both two- and three-digit totals. Include the workload count 241 or the actual current deterministic workload value and compare it with its supplied fixture, without performing another study mutation just to reproduce an old number. Large digits must not revive the earlier `24`/`0` line-wrap defect.
4. At Accessibility Medium and at any narrower width where the padded table cannot fit, the existing labeled stage layout remains readable, vertically scrollable and numerically intact. Test the supported compact orientation. The last Burned section and Table/Graph selector must remain reachable.
5. Keep one complete accessibility element per compact category, not five copies. Preserve the labeled expanded-layout semantics. Inspect the runtime accessibility tree and attempt representative spoken VoiceOver through an authorized supported path; neither source modifiers nor visual screenshots prove spoken traversal.
6. Manually switch Table → Graph → Table, open/dismiss a stage detail and return through Today's Item Spread action. Counts, graph/details and route-entry behavior must remain unchanged. Do not integrate this spacing change before the current route-entry manual gate finishes.
7. Capture before/after screenshots with exact app SHA, fixture namespace, device/OS and appearance. Recompare the final presentation with the rendered official Item Spread guide through Helium. Record the intentional native spacing/fallback adaptation and any remaining difference. Keep PROGRESS-005/018 partial until their actual remaining gates are addressed.

## Ownership and verification

The later fix should own only `Statistics/Views/ProgressOverviewView.swift`, limited to compact table header/row spacing, plus its evidence packet. Coordinate that file with root and the current route-entry QA. No ViewModel, domain calculation, cache, project, routing or fixture edits are needed for the proposed fix.

The meaningful gate is a committed-build manual visual comparison across the affected sizes, with an accessibility-tree check. Existing SRS arithmetic and stage-detail checks are neighboring evidence, not proof of spacing. No static-label, private-layout or coverage-only tests are proposed. This worker ran only `git diff --check`; no Xcode, Simulator or browser activity occurred.

The candidate implementation keeps the intrinsic measurement, `ViewThatFits`, expanded fallback, column order, font styles and first-cell-only accessibility description unchanged. Numeric header/value cells each receive 8-point horizontal padding, Stage header/name cells receive 8-point trailing padding, and horizontal Grid spacing is 16 points. Static diff checks pass. Every rendered criterion above remains pending until integration and independent manual validation.

## Technical Analysis

Intrinsic column sizing prevented digit wrapping but did not provide enough visual separation for short adjacent values. Cell padding uses the available card width while preserving the intrinsic measurement that selects the accessible fallback. It changes neither the SRS data nor the freshly repaired route-entry lifecycle.
