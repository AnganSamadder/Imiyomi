# Adaptive text and subject glyph acceptance

Fixed black foregrounds made lesson glyphs, enabled study actions, search results and other controls use dark ink in Dark appearance. They now reuse `WKColor.textPrimary`, the existing adaptive UIKit label color. `SubjectGlyphView` applies that default to characters, template images, fallback text and loading states. Shared primary buttons use the same semantic color in enabled and disabled states.

The audit covered the app's SwiftUI foregrounds, UIKit text colors and embedded content. Known heatmap cell labels keep contrast based on their fixed cell palette. Black artwork, borders, shadows and scrims retain their intended uses. The adaptive-foreground check runs from both iOS lint entry points and rejects new fixed-black or forced-Light text outside the reviewed exceptions.

## Candidate and automated checks

App source `4ffa856e78ebd133843d5cf9b84f9c1d787d5ff3` includes accepted main `c5f68bd` plus the foreground patch. Later changes correct screenshot assertions and publish this evidence; app and guard source stay unchanged.

The focused `Scripts/test.sh` run passed three rendered unit tests and one UI test on iPhone 17, iOS 26.0. The wrapper completed with exit 0, result-bundle validation, no transport-violation marker and no reported runtime warnings. The result is retained privately as `focused03.xcresult`.

- Characters and missing-character fallback render adaptive ink in Light and Dark.
- Template radical images render adaptive ink in Light and Dark.
- Shared primary buttons render adaptive ink when enabled and disabled at larger text size. The assertion checks their displayed composite, including disabled opacity.
- The lesson UI test checks glyph and Next Subject pixels in Light, Dark and Dark with Accessibility Medium text, then navigates Next and Previous and verifies the original subject returns. Cropping excludes rounded corners and surrounding surfaces from label-pixel counts.

The focused scheme selected the presentation test file and existing UI target. The broad unit target has inherited compilation failures in retired fixture types; no full-suite pass is claimed. The focused wrapper used minima `IOS_FOCUSED_MINIMUM_UNIT_TESTS=3` and `IOS_FOCUSED_MINIMUM_UI_TESTS=1` with these selectors:

```text
-only-testing:WaniKaniTests/AdaptiveForegroundTests
-only-testing:WaniKaniUITests/AdaptiveForegroundUITests/test_lessonGlyphAndNavigationAdaptToAppearance
```

Swift parsing, SwiftLint for the changed test files, the adaptive-foreground audit and diff checks also passed.

## Manual checks

All data is synthetic. The fixture account, isolated run namespace and denied external transport were verified in the actual app process before interaction and after native attachment. The same process and all guards survived the checks, and its network-violation marker remained absent. No owner-account action or phone installation is part of this evidence.

Manual checks resumed through the native T3 Device panel, its pinned `agent-device` CLI and native screenshots. `simctl` supplied the fixture environment because the CLI exposes launch arguments without a launch-environment option. The launch used no reset flag. Earlier Today checks used the approved Simulator controls before native attachment was restored.

| Journey | Appearance and observed behavior | Evidence |
| --- | --- | --- |
| Lessons | Light, Dark and larger-text Dark glyph/action contrast; Next/Previous return to the same subject | [Light](lesson-light.png), [Dark](lesson-dark.png), [larger text](lesson-dark-large-text.png) |
| Today Recent Mistakes | List and flashcard glyphs changed correctly between explicit Light and Dark while retaining the displayed item | Private captures retained |
| Search and definitions | Search input and result navigation worked; Dark results and related cards used white glyphs; tapping a related card opened its native definition | [Search](search-dark.png), [related cards](related-dark.png) |
| Image radical | Local template artwork rendered white in Dark at Accessibility Medium size; detail text and navigation remained readable | [Image radical](image-radical-dark-large-text.png) |
| Extra Study | Disabled and enabled Submit labels adapted; a correct synthetic meaning answer advanced to Reading; Details dismissal preserved the question, count and later `へや` draft across navigation and appearance changes | [Dark](extra-study-dark.png), [Light](extra-study-light.png) |
| Progress | Add Item List label and native menu were readable in larger-text Dark; adding a local list worked; Light showed dark labels and glyphs | [Light](progress-light.png) |
| Community | Done adapted in Light and Dark; topic navigation and Done dismissal worked without posting or editing | [Dark](community-dark.png) |
| Redo Lessons | Finish Redo Lessons used white text in Dark and reached the completion screen and Return to Today | [Replay](replay-dark.png) |

## Limits

Live System-mode switching remains inconclusive on this Simulator. Both the native appearance command and `simctl` reported Light, while Apple Settings and the app's System mode rendered Dark. Explicit app Light and Dark choices updated correctly. Exploratory System-mode tests failed against that inconsistent effective appearance; their source and result bundles remain private diagnostics and are not counted as passing checks. No UIKit workaround was added on that evidence.

Settings save-failure Retry uses the audited semantic foreground, but its specific failure/retry journey was not manually rerun. The current fixture and draft were preserved. The replay fixture showed two unavailable related subjects; that error state remained readable, and replay completion worked. These checks do not establish full data or reference-content coverage.

VoiceOver, orientation, increased contrast and physical-device appearance were not retested for this slice. Final combined phone validation and installation wait for the adaptive foreground, shared appearance and reading-label PRs to merge.
