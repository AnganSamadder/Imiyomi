# Extra Study rejected-answer heading contrast

Rejected-answer headings now use the sheet's normal text color while retaining the yellow warning symbol. Manual inspection covers the Meaning and Reading branches, with accepted alternatives still separate. This supports EXTRA-006/011 presentation and navigation checks only; it does not accept grading policy or whole parity.

## Source, checks and safety

Base `6467edd3b50fa6fdcfed47ff93144adae8cd59ba`; product `34eaecd0711d09e1d65a906bca692b4ad7c52015`. The sole changed file is ExtraStudyView: a private Label helper replaces two all-yellow labels. Text, icon, font, branch conditions, answer lists, interaction, persistence and transport are unchanged.

Before implementation, three checks required legible warnings in sampled appearances/text sizes, retained accepted/rejected grouping plus scrolling/dismissal, and a final read-only official comparison. The [prior Light/Default image08](../extra-study-detail-contrast-2026-09-15/EXTRA-006-08-detail-light-default.png) is the unchanged-base failure reference. No new rotation matrix was needed for this color-only change; the [preceding packet](../extra-study-detail-contrast-2026-09-15/README.md) records unchanged-layout landscape interaction.

Only the owned iPhone17 Simulator, iOS26.0.1 build23A8464, was used. Built and installed debug-dylib SHA-256 matched `26185fdc3015d1c9cd4ce596cb73b4617752e2dcb343e6d5445dc37e97f06c66`. Actual arguments and all three fixture guards were checked before each manual launch:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=<namespace below>
```

PID10634 used preserved `canonical-extra-detail-20260915`, Default text, `activeMidLevel`. PID11467 used fresh `canonical-extra-warning-multi-20260915`, Accessibility Medium, and the existing `-FixtureExtraStudyMultiSubject` flag. PID16091 relaunched that multi-subject partition at Default after the focused test. All three explicitly used `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -UITestingInitialSettings`, with the corresponding `UICTContentSizeCategoryL` or `UICTContentSizeCategoryAccessibilityM` argument. No fixture code or partition was reset. Both namespaces' violation markers were absent in the freshly resolved data container at16:03:45 UTC; the multi-subject marker was also absent after the last manual check at16:11 UTC. These limited checks are not exhaustive network proof. No owner-account mutation, credential access or unrelated device change occurred.

## Manual interaction log

All times are September15, 2026, UTC, on product34eaecd0. These are manual Computer Use/touch interactions and Simulator captures, not XCUITest screenshots. Eight images distinguish the two conditional warning branches, each at Light/Dark and Default/Accessibility Medium. The initial plan's smaller estimate expanded because Room cannot render a rejected Reading.

| IDs/state | Steps and expected behavior | Observed result/evidence |
| --- | --- | --- |
| EXTRA-006/011, Room, Light then Dark/Default,15:54–15:56 | Settings three touch swipes, Extra Study; verify restored ungraded Readingへ/progress1/2. Reading Done, Subject Details; inspect warning, change Dark, then sheet Done. | Meaning heading is dark on white in [01](EXTRA-006-01-meaning-warning-light-default.png),15:55:27, and light on dark in [02](EXTRA-006-02-meaning-warning-dark-default.png),15:55:42. Yellow symbol, accepted Chamber, rejected House and explanation remain distinct. Done returns to the same ungraded Reading/progress. Software keys were hidden with the existing accessory visible before Reading Done; no clean hardware-keyboard claim. |
| EXTRA-006/011, Room, Dark then Light/Accessibility Medium,15:56–15:58 | Fresh multi-subject launch, Settings seven touch swipes, Extra Study, Recent Mistakes showing three items. Open Subject Details directly from empty Meaning, inspect, change Light, Done. | Heading fits and is readable in [03](EXTRA-006-03-meaning-warning-dark-axm.png),15:57:57, and [04](EXTRA-006-04-meaning-warning-light-axm.png),15:58:11. Accepted/rejected content is unchanged. Direct detail navigation does not grade the empty Meaning. |
| EXTRA-006/011, Part, Light then Dark/Accessibility Medium,15:58–16:00 | In the local queue type `room`, inspect, explicitly Submit, Continue; type `heya`, inspectへや, explicitly Submit, Continue. On 部 Meaning, open details without answering. Swipe upward once to Readings; change Dark. | Both explicit Room answers give Correct and advance to Part. Part's actual rejected-Reading branch is visible in [05](EXTRA-006-05-reading-warning-light-axm.png),15:59:40, and [06](EXTRA-006-06-reading-warning-dark-axm.png),16:00:00. Heading is readable in both, with accepted alternatives separate. The fixture's rejected Nanori value `None` is synthetic metadata, not an official rejected-answer claim. |
| EXTRA-011, Part, Dark/Accessibility Medium,16:00 | Swipe back to top; inspect Part identity/Department/Club, then Done. | Top content remains reachable. Done returns to empty, ungraded Part Meaning; the two completed Room questions remain represented in progress. No new image duplicates the color-state captures. |
| EXTRA-006/011, Part, Light then Dark/Default,16:08–16:10 | Reuse the tested binary; relaunch the same multi-subject partition at Default. Settings three swipes, Extra Study, inspect Part/progress, open details and swipe to Reading. Change Dark, then Done. | Restores1/3 subjects and2/6 questions complete, with Part Meaning unanswered. Both Reading headings remain readable in [07](EXTRA-006-07-reading-warning-light-default.png),16:09:20, and [08](EXTRA-006-08-reading-warning-dark-default.png),16:09:34. Done returns to the unchanged empty Part question/progress. |

No spoken VoiceOver result is claimed: the native app tree exposed Simulator chrome rather than app elements. The warning wording and symbol preserve non-color semantics by source inspection, not a spoken audit. Playback, error/retry and other screen families were not manually exercised here.

## Official visual/semantic comparison

The unchanged Room reference from the [preceding packet](../extra-study-detail-contrast-2026-09-15/README.md) was observed in rendered Helium before this color-only implementation. Final comparison used a new signed-out Helium Incognito window so owner navigation was absent from the visual reference: [Part Readings](https://www.wanikani.com/kanji/%E9%83%A8#reading) around16:02 UTC and [Room Meaning/Reading](https://www.wanikani.com/vocabulary/%E9%83%A8%E5%B1%8B#meaning) at16:04 UTC, rechecked after the last manual interaction at16:10 UTC.

Part displays a large Readings heading, a thin rule, three horizontal On’yomi/Kun’yomi/Nanori columns, followed by mnemonic, gray Hints panel and similar-kanji cards. On’yomi is emphasized; `None` denotes absent Nanori. It is not a rejected answer. The fixture intentionally encodes a rejected value to exercise the conditional native presentation; exact official grading applicability is unverified. Room uses large Meaning/Reading headings, primary meaning, word type and explanation, with reading/audio below. The official pages do not show this native blacklist heading. Its readable text plus warning symbol is a native explanatory adaptation, not a copied website color or live-result comparison.

An initial typed Part URL became a local-file error. One direct address-field retry loaded the correct official page, then the signed-out window supplied the visual reference. The failed address attempt is not website evidence. The original signed-in session remains untouched. No lesson/review, note/synonym, audio or account control was activated. No website mutation was performed.

Computer Use supplied inline native-browser screenshots and screenshot bytes but no documented file-export API. This public URL/time/structure record replaces a durable website PNG; no account-bearing capture was copied into the repository. Native cards/vertical sections, synthetic content differences, missing snapshot actions/relationships and exact live Extra Study limitations remain as recorded previously. Website mobile/dark states were not observed.

## Focused automated evidence

Incremental build exited0; the complete quiet log contains only the existing manual-target-order warning and dependency notes. No clean/full suite is claimed. The unchanged critical `WaniKaniUITests.test_extraStudyFixture_kanaChartEditsAndRestoresReadingWithoutGrading` passed one test, zero failed/skipped,175.45811009407043 seconds, xcodebuild exit0, finished16:07:14.415 UTC. The complete quiet log, result summary and test tree were read; the app fingerprint was unchanged. It protects chart/draft restoration, explicit grading and actual detail dismissal, not color or the rejected-Reading branch.

Actual test PID14810 was observed at16:04:23 UTC with fixture arguments and all three guards, namespace `extra-kana-test-841DE851-7D20-4384-988C-A40E705A91B2`. Only that observed launch is credited. Raw images, build log, `warning-ui.log` and `warning-ui.xcresult` remain under `.local/project-ops/extra-study-answer-warning/`.

## Technical Analysis and remaining gaps

The shared private heading applies the existing scheme-aware primary text color only to its title; the redundant warning symbol keeps its yellow accent. No new color constant, root appearance setting or grading rule was introduced. Source review found no blocker and identified the existing multi-subject fixture needed for Reading coverage. Combined review confirmed all eight images match their raw captures without private data and independently verified the focused test result. It found no material issue in the scoped presentation evidence; numeric/icon contrast, VoiceOver and official answer semantics remain unaccepted.

This accepts sampled heading readability, not numeric contrast, full icon-contrast conformance, VoiceOver or full answer semantics. The prior first fast-entry result, Meaning Done submission behavior, exact live subject/study content, complete hardware-keyboard behavior, End Session clipping and other whole-parity gaps remain open. No inventory verdict promotion or exclusion is granted.
