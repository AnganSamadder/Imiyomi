# Today: empty level versus empty kanji category

October 6, 2026. Bounded supporting IDs: TODAY-009, TODAY-019, TODAY-020. Base: `a7e252ce30455535b4ee5569b831040e0eea175f`. This packet records an implementation and pending validation, not a parity verdict.

## Source observations

- Independent manual QA reported that committed build `12d9fc78` displayed Level 1 with 320 radicals, zero kanji and zero vocabulary, then incorrectly said “Current-level subjects will appear after synchronization.” This worker did not operate the Simulator or capture that observation. The integrator owns the corresponding manual evidence packet.
- The integrator observed the rendered official [Level Progress guide](https://knowledge.wanikani.com/widgets/level-progress/) in Helium through Computer Use at approximately 16:49–16:50 UTC. Its three category counts and 90% kanji threshold are recorded in [the workload observation packet](../workload-persona-contracts-2026-10-06/README.md). The official illustration has nonzero categories; it does not demonstrate an official zero-kanji state. No live-account mutation was performed for this work.
- Static inspection of `DashboardHomeView.levelProgressCard` found that its zero-threshold branch ignored the radical and vocabulary totals. `DashboardProgressSnapshot` supplies the three category totals but no independent catalog-completeness flag. Therefore the replacement describes the current data, not a claim that the actual WaniKani level contains no kanji.

## Written acceptance criteria

1. When kanji exist, retain the existing rounded-up 90% threshold and capped passed count. Do not invent a threshold from radicals or vocabulary.
2. When kanji total is zero but radicals or vocabulary are present, retain all three category rows and show “No kanji in the current-level data.” Do not imply that every current-level subject is missing, that synchronization will add kanji, or that the account has leveled up.
3. When all three category totals are zero, preserve the distinct existing synchronization guidance. This change does not redefine loading, failed sync or new-user behavior.
4. Retain the Level Progress title, level number, semantic category colors, passed/total labels and View level details action in their existing order.
5. On a committed integrated build, manually revisit Today → Level Progress with the high-workload fixture. Check 320 radicals, 0 kanji and 0 vocabulary; scroll the whole card; open View level details and return. Capture the final state in Light/Default, Dark/Default and Accessibility Medium, including the footer and navigation control. Inspect wrapping, clipping and readable contrast. Attempt representative VoiceOver traversal and record any exact platform limitation.
6. Check an active mixed-subject fixture still presents its real kanji threshold, and a genuinely empty/new-user fixture retains its distinct empty guidance. Compare the final native hierarchy again with the public rendered guide; do not describe the synthetic zero-kanji fixture as an observed official account state.

## Implementation and verification boundary

The only product change is an additional condition in the private SwiftUI footer branch. The worker did not add a public presentation abstraction solely to test this label choice. There is no independent public behavioral seam here; the closest useful regression check is the manual state comparison above. Existing threshold UI coverage remains unchanged.

No Xcode build, automated test, Simulator interaction, website observation or screenshot was performed by this worker because the independent QA agent owns the single expensive-tool and Computer Use lane. `git diff --check` is the available static check. Compilation and all post-fix visual/interaction checks remain unverified until the integrator records their results. No inventory or evidence-index status is changed by this packet.

## Technical Analysis

The old footer inferred absence of all current-level data from the kanji total alone. The added radical/vocabulary check confines that inference to an entirely empty category set and describes a populated set with zero kanji accurately. The three rows, positive-kanji threshold, navigation, repositories and fixture composition are unchanged.
