# Study content labels

Study and definition screens now use one heading for each answer family. Untyped vocabulary readings appear directly below Reading. Kanji keeps On’yomi, Kun’yomi and Nanori groups. Primary, Also Accepted and Not Accepted remain separate from reading type.

Nested sections use Mnemonic or Explanation. Flat pages keep Meaning/Reading qualifiers so the two explanations remain distinguishable. Radicals use Name; subjects with no readings do not get an empty Reading section. Notes, synonyms, audio, navigation, grading and saved sessions keep their existing behavior.

## Coverage

| Audited case | Verification |
| --- | --- |
| Review vocabulary reading | Expanded details, light and dark at Accessibility Medium, both families and Undo exercised by the focused UI test; dark manual screenshot below. |
| Review vocabulary meaning | Same focused test; manual Room feedback shows the answer immediately under Meaning. |
| Review kanji reading | Manual Part feedback retains all three types and actual answer roles; Undo returns to the ungraded prompt with its question count intact. |
| Review radical | Source checks the Name label and skips the reading column; empty-reading policy test passes. Native radical Name verified in lesson study. A separate radical review was not manually accepted. |
| Kana vocabulary without readings | Source checks the actual readings array, preserving available audio independently. Empty-reading policy test passes. This native state was not separately exercised. |
| Last Answers | Manual history entry retains one Meaning and Reading heading, qualified explanations and related-definition navigation. Returning preserves review feedback and count. |
| Lesson meaning/name | Manual Ground → School → vocabulary navigation; Ground uses Name and Mnemonic. Answer roles retain their identity without repeating Meaning. |
| Lesson reading | Manual vocabulary shows one heading and no generic type label; kanji hierarchy UI test and its accessibility audit pass. |
| Lesson quiz reference | Focused wrong-meaning test and manual keyboard submission → Meaning reference → Done preserve the exact incorrect feedback. The reading branch shares the tested reading renderer; its sheet was source-reviewed rather than separately driven. |
| Subject browser and Extra Study | Manual kanji definition shows all type/status distinctions. Extra Study vocabulary has one Reading heading, separate accepted/rejected meanings, qualified explanations and working Done return. |

## Automated checks

Label acceptance and screenshots use commit `767d20f`, based on accepted main `c5f68bd`. The later integration merge `8e001ef` retains PR #199’s accepted semantic-foreground changes. Its overlapping edits were limited to glyph/action foregrounds, were reviewed directly, and passed the foreground guard, parsing and added-line lint. The original matrix was not repeated for that color-only merge. The subject-search/definition UI journey subsequently passed against the integrated foreground source. The final combined app/phone build belongs to the integration owner.

All verification used an isolated iPhone 17 Simulator on iOS 26.0, synthetic accounts, distinct fixture storage and denied external transport. Device interaction used the native T3 Device panel and its pinned agent-device CLI. Simulator launches supplied `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, an isolated run ID and `-UITesting`; process guards were checked after CLI attachment.

- 35 unit tests passed: seven new presentation cases, three existing quiz-reference policies and 25 pitch-presentation neighbors.
- Four selected UI checks passed across focused runs: expanded review details in light/dark at larger text with Undo, lesson primary/accepted/rejected reading hierarchy, wrong-answer quiz reference navigation, and subject search with definition/related-subject navigation and study-material Cancel.
- Focused safety wrappers passed seven presentation tests plus the reference UI test, then the subject-search UI journey after foreground integration, with explicit minima, result-bundle validation, transport inspection and runtime-warning rejection. No runtime warnings or transport violations were reported.
- The reading hierarchy UI check ran the hit-region, sufficient-description, text-clipping and trait audit without waiving findings.
- Xcode generation, Swift parsing, added-line lint and diff checks passed.

The first two focused runs exposed test assumptions: inherited mnemonic identifiers matched multiple descendants, a reference test targeted an absent keyboard toolbar Done button, and feedback was queried as static text instead of its combined accessibility element. The corrected tests select a specific descendant, submit through the keyboard and assert the feedback element’s exact label. Production source did not change between those runs. Hosted review also caught old subject-search title/accessibility expectations; the corrected test retained its content, navigation, accessibility and Cancel assertions and passed the focused safety wrapper.

The canonical broad test target could not compile unrelated legacy account/community cleanup and ReviewsViewModel tests whose types are absent from the current application. A temporary local XcodeGen source selection compiled the three relevant unit-test files; canonical projects were regenerated afterward. No project or test-isolation configuration change ships in this PR. This is focused verification, not a full-suite pass.

## Screenshots

The existing [synthetic baseline](../review-appearance/cards-dark.png) shows Meaning repeated inside its disclosure. The new screenshots use only fixture content.

| Screen | Capture |
| --- | --- |
| Review vocabulary reading, dark/larger text | [Reading](review-reading-dark-large.png) |
| Review vocabulary meaning, dark/larger text | [Meaning](review-meaning-dark-large.png) |
| Review kanji types and roles, light | [Kanji](review-kanji-light.png) |
| Lesson reading types and roles, light | [Lesson](lesson-reading-light.png) |
| Quiz reference, light | [Reference](quiz-reference-light.png) |

The public [Engineer vocabulary page](https://www.wanikani.com/vocabulary/工学者), [Life kanji page](https://www.wanikani.com/kanji/生) and [subject API](https://docs.api.wanikani.com/20170710/#subjects) were checked. The website distinguishes vocabulary explanations from kanji mnemonics; the API defines reading type, primary priority and accepted-answer status independently. Native disclosures and flat cards remain deliberate app layouts.

No phone installation, live-account operation, orientation acceptance or spoken VoiceOver pass is claimed by this slice. Combined phone delivery follows the separate integration gate.
