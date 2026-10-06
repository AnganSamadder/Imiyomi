# Item Spread stage details and table accessibility

October 6, 2026. Base `e3fe6617`; isolated branch `fix/progress-stage-details-20261006`. Supporting IDs: PROGRESS-005/018 and TODAY-025/026/027/028. No inventory verdict changes belong to this slice.

## Observed gap

The root observed the official rendered [Item Spread guide](https://knowledge.wanikani.com/widgets/item-spread/) through Computer Use in Helium at approximately 17:30–17:32 UTC. Its recorded comparison is in `docs/acceptance/confirmed-account-projection-contracts-2026-10-06/README.md`. Independent QA compared it again at approximately 17:50 UTC and reported that the native graph lacks visible per-stage type details. Those observations belong to root and QA, not this worker. The official graph presents eight active stages, blue radical/pink kanji/purple vocabulary components and a Details action. Burned belongs to the aggregate table, not that graph.

Current native source renders eight total-only bars and puts type counts only in accessibility values. The five-category table combines four Apprentice stages and two Guru stages, so it cannot supply each of the eight stage breakdowns. QA also observed the same complete table-row accessibility label on all five compact cells. The current GridRow-level label modifier can propagate to each cell; the accessibility-size stacked presentation does not have that duplicate-cell problem. Spoken VoiceOver impact remains unverified.

## Written acceptance criteria

1. Keep the eight existing stage identities and their exact counts. Render radical, kanji and vocabulary portions in the existing semantic blue, pink and purple colors, with visible full-word labels. Preserve total-relative bar scale, Table/Graph selection, all five aggregate table categories and the existing Burned explanation.
2. Every graph stage, including zero-total stages, has a visible native Details button with at least a 44-point hit area. Opening it names the selected stage and displays Radicals, Kanji, Vocabulary and Total numerically, including zeros. Do not require hover or accessibility output to discover these values.
3. The detail is scrollable and dismissible through Done, the normal sheet gesture and keyboard cancellation. Keep native Dynamic Type scaling. Do not split count digits or truncate labels at Accessibility Medium. Returning to Graph preserves the existing selection and scroll context; opening a different stage displays that stage's values.
4. The compact table exposes one complete semantic element per category. Put that semantic label on the first cell and hide the four redundant numeric cells from accessibility instead of setting the same modifier on the GridRow. Preserve all visible columns and the accessibility-size layout.
5. On an integrated committed build, manually open all eight stage details, including a nonzero and zero stage. Verify each type sum equals that stage's total and that Apprentice/Guru individual counts remain distinct from aggregate table counts. Use a mixed-type fixture as well as the radical-only workload fixture before claiming all colors and labels were exercised.
6. Repeat the changed graph/detail and compact/expanded table families in Light/Default, Dark/Default and Accessibility Medium. Scroll to the final stage, open and dismiss it, switch Table/Graph both ways and re-enter Progress. Check Done reachability, keyboard cancel, contrast, clipping and supported compact orientation. Inspect the accessibility hierarchy for one compact-row semantic element, then attempt representative spoken VoiceOver through an authorized supported path.
7. Reobserve the public official guide in Helium after the change and compare visible stage/type information and actions. The per-stage native button and sheet replace hover/global Details presentation, not the underlying information. No live account action, mutation, authentication or credential access is required or permitted.

## Verification boundary and ownership

Only `ProgressOverviewView.swift` changes. No ViewModel, count calculation, repository, shared cache, fixture, root navigation or project file changes. The root holds the build/Simulator/Computer Use lane. This worker performs static inspection and `git diff --check`, with no runtime test or fresh website observation. No private-view static-label tests are added. Root must compile the integrated change and QA must record the final manual interactions and screenshot provenance before any verification claim.

## Technical Analysis

The graph discarded visible type composition despite receiving complete per-stage counts. Stacked semantic-color segments and explicit Details expose the existing data without changing its source. Moving the compact row's accessibility description to its first cell prevents GridRow modifier propagation from creating five copies of the same semantic row.
