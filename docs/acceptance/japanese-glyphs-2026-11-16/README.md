# Japanese kanji glyphs

Native study text now explicitly uses Japanese typesetting. The app retains its existing system fonts, weights, English locale and Dynamic Type sizes. This prevents regional fallback from drawing Chinese forms of shared Han characters.

These images were rendered by the same Simulator test at the same size and weight. The control forces a surrounding Chinese typesetting context; the result adds the production Japanese modifier. They contain only the character 新, with no account data.

| Chinese fallback control | Japanese result |
| --- | --- |
| ![Chinese form of 新](chinese-control.png) | ![Japanese form of 新](japanese.png) |

## Verification

- The regression failed before the language hint, with 16 Japanese-form mismatches across 新, 直, 骨 and 新しい, light/dark appearances and standard/accessibility text sizes. The Chinese control differed from the Japanese reference in every case.
- After the fix, both `JapaneseTypographyTests` methods passed. English text retained identical rendered font output, and accessibility text grew in both dimensions.
- Both `ReadingSubmissionUITests` methods passed. They exercised keyboard Return and Submit, kana finalization and Undo in light and dark/larger text. Their retained screenshots were visually checked for Japanese and English readability.
- No xcresult runtime warnings or test-run transport-violation markers were found. SwiftLint and diff checks passed.

The focused run used the hermetic WaniKani scheme with `WANIKANI_NETWORK_DENY_ALL=1` and a unique fixture run ID:

```sh
xcodebuild test -project apps/ios/WaniKani.xcodeproj -scheme WaniKani \
  -destination 'platform=iOS Simulator,id=<isolated-simulator>' \
  -derivedDataPath <derived-data> -resultBundlePath <result.xcresult> \
  -only-testing:WaniKaniTests/JapaneseTypographyTests \
  -only-testing:WaniKaniUITests/ReadingSubmissionUITests \
  -parallel-testing-enabled NO -jobs 2 \
  WANIKANI_UI_TEST_RUN_ID=<unique-run-id>
```

## Remaining acceptance

The repository wrapper could not import on this Mac because `os.waitid` is unavailable. The direct Xcode run passed 2 unit and 2 UI tests; this is not a wrapper pass. Result counts, runtime warnings and the transport marker were checked separately.

Manual Device-panel interaction remains blocked. The available device was held by another session, and the Device panel did not discover a separate newly created Simulator. That unused Simulator was removed; the other session was left intact. The public WaniKani 新 page was fetched, but rendered website comparison was unavailable because the Computer Use browser host was unavailable. The supplied reference images and native renderings were compared instead.

Physical-device installation, spoken VoiceOver and orientation checks were not performed. UIKit-backed Community text is outside this SwiftUI glyph check. Japanese typesetting can also affect paragraph wrapping or spacing; English localization and font choice are unchanged.
