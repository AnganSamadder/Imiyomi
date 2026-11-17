# Japanese study glyphs

Japanese study text now marks Japanese graphemes with `languageIdentifier = "ja"`. `Text(japanese:)` handles ordinary study text; `WKMarkupText` preserves its existing highlights while adding the same language attributes. This selects Japanese forms of shared Han characters without changing fonts, weights, text sizes, English language metadata or English paragraph wrapping.

The study glyph, reading, mnemonic, context, history, note, catalog and saved-definition paths use this rendering. Existing layout, navigation and grading behavior remains in place.

## Glyph comparison

Native iOS renders at the same size and weight. The control supplies a surrounding Chinese typesetting context; the result uses the production Japanese text initializer. These are synthetic character samples, not phone screenshots.

| Chinese fallback control | Japanese result |
| --- | --- |
| ![Chinese form of 新](chinese-control.png) | ![Japanese form of 新](japanese.png) |

## Automated verification

The direct hermetic Xcode runs passed **4 distinct unit tests and 10 distinct UI tests** on an isolated iPhone 18 Pro Simulator running iOS 27.2, with external network transport denied.

| Check | Result |
| --- | --- |
| Regional glyph rendering | 新, 直, 骨, 令, 道, 海, 者, 都, 真, 角, 冷, 誤 and 新しい matched the Japanese reference and differed from the Chinese control in light/dark and standard/accessibility text sizes, 52 combinations. The original missing hint failed the 16 original combinations before the fix. |
| English text | Single-line title and 16 wrapped-paragraph comparisons retained identical pixels and dimensions at body/footnote sizes, widths 280/340, and standard/accessibility Dynamic Type. Larger text still grows. |
| Mixed attributed text | Characters, supplementary Han, variation selectors, existing English language metadata, font and highlight colors were preserved. Only Japanese graphemes gained Japanese language metadata. |
| Reading submission | Standard light, standard dark and larger dark: keyboard Return/Submit, kana finalization, feedback and Undo passed. |
| Lessons and reference navigation | Light/dark examples and components, nested definitions, back navigation and retained study position passed. |
| Reviews and reference navigation | Light/dark related definitions, back navigation, feedback preservation and Undo passed. |
| Screen headers and quiz | Light/dark Today/Progress/Lesson header geometry, quiz navigation and kana chart entry/return passed. |
| Offline references | Dark/larger-text search, definition navigation and missing-asset fallback passed. |

The main scoped batch executed 4 unit and 9 UI tests with no failures. After one additional cached-list label received the same initializer and a line was wrapped for lint, the follow-up executed the same 4 unit tests plus the offline UI test, also without failures. The unaffected study results were retained. No whole-product suite pass is claimed.

Both result bundles passed separate executed-count and runtime-warning checks. Neither run produced a transport-violation marker. Changed-line SwiftLint across 22 Swift files, adaptive foreground audit and diff checks passed.

## Manual acceptance and screenshots

Fresh final-source Device-panel acceptance used the synthetic active account, standard iOS text size, and English with Chinese in the language preferences. The owner's account and phone were untouched.

- Light: Today, Lesson study, readings and highlighted mixed mnemonics/notes, component definition and back, Progress, subject catalog, Settings.
- Dark: actual Appearance menu selection, Settings, Review keyboard/input, incorrect feedback, Details and Undo. Undo returned the same subject/count with a blank answer field.
- Light/dark automated navigation screenshots were independently inspected as well. An early definition capture missed the glyph during navigation; a settled manual recapture confirmed it visible. The settled screenshot below is the accepted evidence.

All app screenshots below use standard text size. They are native screenshots, not mockups. Fixtures contain synthetic content and account state.

| Review, dark | Lesson, light | Reading and notes, light |
| --- | --- | --- |
| ![Review feedback](review-feedback-dark.png) | ![Lesson study](lesson-light.png) | ![Reading details](lesson-reading-light.png) |

| Definition, light | Subject catalog, light | Settings, dark |
| --- | --- | --- |
| ![Definition](definition-light.png) | ![Subject catalog](catalog-light.png) | ![Settings](settings-dark.png) |

Additional captures: [Review input](review-input-dark.png), [Review Details](review-details-dark.png), [Today](today-light.png), [Progress](progress-light.png), [Settings light](settings-light.png).

## Additional read-only display coverage

The lesson-quiz reference's User Synonyms, locked editor's Unadded synonym and kana chart's Current answer also use the same Japanese text initializer. Existing modifiers and state behavior are unchanged. After these additions, the 4 unit tests and the supported native quiz-to-kana-chart UI test passed again, with clean executed-count/runtime-warning and transport checks. The distinct passing-test count above is unchanged because this repeats existing checks.

Three additional legacy/accessibility checks were attempted and failed. The legacy kana-chart test requests the retired `signedOut` account scenario and stops during fixture admission before reaching the chart; its test and selector source are unchanged from main. The frozen-save Accessibility XXXL test fails to scroll the saved-change note into view. The full lesson reference audit flags contrast on the native Done button. Both latter failures reproduced at the same assertion/control on the clean pre-addition commit `0414dc80`, with the same fixture and Simulator. They remain inherited test limitations; no audit rules or test assertions were weakened, and the failed runs are not counted as passes.

## Limits

The repository test wrapper cannot import on this Mac because `os.waitid` is unavailable. The changed-line lint helper also requires a newer Python than the installed 3.9. Direct Xcode and SwiftLint checks plus separate result/transport checks passed; these are not wrapper-pass claims.

Rendered website comparison was unavailable because the Computer Use browser host was unavailable. The public WaniKani 新 page and the supplied reference screenshots informed the glyph comparison. Physical-device installation, iOS 17 runtime rendering, spoken VoiceOver, other orientations and exhaustive device coverage were not performed. SDK availability was checked for the iOS 17 deployment target. Community content and editable UIKit-backed fields are outside this study-display glyph change. Corrected Japanese glyph advances can affect mixed-language line wrapping; the pixel-preservation checks apply to English text.
