# Level item breakdown QA

The breakdown groups items into Radicals, Kanji, and Vocabulary, with independent dropdowns and item counts. Each group sorts current SRS stages from highest to lowest. Subject IDs break ties; Lessons follow reviews, and Locked items follow Lessons. Kana vocabulary belongs to Vocabulary.

Cards show the current SRS name. Permanent Guru credit still determines the level completion counts, including items that later return to Apprentice.

## Source and environment

App source: `7340647dd9e63bf0bd8beb241b8fbd4228beec3d`. iPhone 17 Simulator, iOS 26.0.1. Synthetic fixture accounts used isolated run namespaces and denied external transport. No phone installation or live account actions were performed.

## Automated verification

- `swift test --package-path apps/ios --scratch-path apps/ios/build/BreakdownCore --filter ProgressSnapshotTests`: 9 passed, 0 failures. Covers type order, descending current SRS, stable ties after input reversal, kana vocabulary, level filtering, empty categories, and permanent-credit preservation.
- Focused native run: 3 UI tests passed, 0 skipped or failed. Wrapper exited 0 with minimum counts 0 unit / 3 UI and result, transport, and runtime-warning checks. Results: `apps/ios/build/BreakdownUI05.xcresult`; DerivedData: `apps/ios/build/BreakdownNative`.

The UI selectors were:

```text
WaniKaniUITests/ProgressCoverageUITests/testLevelBreakdownHasIndependentTypeDropdownsAndDetailNavigation
WaniKaniUITests/ProgressCoverageUITests/testLevelBreakdownHasIndependentTypeDropdowns_darkLargerText
WaniKaniUITests/WaniKaniUITests/test_todayProgressSummaries_openNativeProgressDetails
```

The native tests cover type-header order, separate controls, Burned before lower-mastery items, opening and closing sections, item detail and Back, and the Today shortcut. The first interaction run exposed SwiftUI accessibility identifier propagation from the outer disclosure into its children. Moving identifiers onto the labels fixed it; the final native run passed.

## Manual verification

The Light/standard pass checked whole-row taps, opening Kanji while Radicals stays closed, opening and closing Radicals without closing Kanji, visible Burned → Guru → Apprentice order, and detail/Back with scroll and expansion retained. It found the identifier issue described above; the final native tests rechecked the fix.

The final Dark/Accessibility Medium pass independently repeated the toggles and detail/Back journey, inspected the two-column cards, and confirmed distinct group/card identifiers. Changing to Level 2 reset the groups to collapsed. Opening its empty Kanji group showed “No kanji in this level.” Vocabulary included kana-only おはよう and announced “1 item”.

The final Light/default-text pass confirmed readable primary text, counts, spacing, and the distinct identifiers on all three collapsed groups.

![Light appearance with collapsed type groups](light-groups.png)

![Dark appearance with larger text and Kanji expanded](dark-large-kanji.png)

![An empty Kanji group on another level](dark-large-empty.png)

## Reference and limits

Compared the rendered public [WaniKani Level Progress guide](https://knowledge.wanikani.com/widgets/level-progress/) and [SRS stages guide](https://knowledge.wanikani.com/wanikani/srs-stages/). Independent native dropdowns and descending current mastery implement the requested study view; permanent level credit keeps its existing meaning.

Full VoiceOver operation, smaller devices, orientation changes, largest Dynamic Type sizes, and physical hardware were not tested. The existing headline level counters exclude kana vocabulary; the dropdowns include it. That existing counter behavior is outside this breakdown change. This change does not alter scheduling, grading, sync, or account storage.
