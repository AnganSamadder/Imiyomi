# Extra Study content separation at the tab bar

The final candidate keeps Extra Study content from showing through floating tab labels without covering the answer controls when the software keyboard appears. Manual testing rejected the first candidate because its cover obscured Submit at Accessibility Medium, despite a passing UI test. Both that failure and the corrected interaction are retained here.

This packet supports the layout and navigation checks for EXTRA-007, EXTRA-008, EXTRA-009, EXTRA-011, EXTRA-012, EXTRA-017 and the EXTRA-022/023/024 chart neighbors. It does not accept whole requirements or resolve all Extra Study accessibility and website-comparison gaps.

## Source and acceptance checks

Base `67c3d9fdaaa1dce05e18a18d714feb92240ec918`. Initial candidate `78aa0dfa6aa53d947edb3bfa11d80a2535cc36f3` enabled the existing AppScreen bottom cover. Final product `81e4b989a22044861002c6db6bb380a9be4b7f7f` suspends that cover while the software keyboard is presented. Only ExtraStudyView changed. Shared AppScreen, root navigation, project configuration, study rules, chart ownership, storage and transport are unchanged.

Written before implementation, the checks required readable tabs during recovery and scrolling, reachable bottom controls, unchanged Retry and chart/input behavior, sampled Light/Dark/Default/Accessibility Medium and landscape interaction, a focused existing UI journey, and a final read-only Helium comparison. The manual keyboard failure added an exact discriminator: failed-save Retry, End Session, outside dismissal, then focus Meaning. The final candidate repeated that sequence.

The [earlier pending-save images10/11](../extra-study-kana-save-2026-09-15/README.md#manual-interaction-log) are the pre-change tab-bleed reference. Their product matches this base. They show a Reading draft; the new recovery check starts at Meaning and is not presented as identical question content.

## Safe setup

All manual interactions used the owned iPhone 17 Simulator, iOS 26.0.1 build23A8464. Initial candidate debug dylib SHA-256 `db48657203257f78838e8588f058f446ec6c94de12dddc6ae75963f0d693b47f`. Final built and installed dylibs both matched `bd9a717d19837f9f666ded2893f3e80c889a5c1def58cf07c14b85cae8b0339c`.

Actual process arguments and these three allowlisted environment values were checked before manual interaction:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=<isolated namespace below>
```

PID90604 used `canonical-extra-tab-final-20260915` for the first candidate. PID92432 used fresh `canonical-extra-tab-corrected-20260915` for the correction. Both explicitly launched with `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -UITestingInitialSettings -FixtureExtraStudySessionWriteFailsOnce -UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityM`. PID94301 relaunched the corrected namespace with `UICTContentSizeCategoryL` and without the failure flag. No namespace was reset. Before the final automated run, the freshly resolved corrected-namespace network-violation marker was absent at15:06 UTC. This is a limited marker check, not exhaustive network proof.

No live account, credential, private endpoint, live practice session or owner setting was used. Theme and text changes affected only the isolated Simulator fixture. No shared service or unrelated device was reset.

## Official comparison

The public [Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) was inspected read-only through rendered Helium Computer Use before implementation at14:44 UTC and after the final manual flow at15:06 UTC on September15, 2026. The visible page had a white background, prose below a widget image, grouped mode links, and explanations of retained progress and queue rollover. The unchanged Typing guide observation from the [kana packet](../extra-study-kana-2026-09-15/README.md) remains supporting evidence for shared chart behavior.

The native flow retains the guide's mode names, optional-practice purpose, unfinished draft/progress and return to practice modes. The native tab bar and local save-warning UI have no exact counterpart in this public guide. Separating tab labels from scrolling cards is an iOS adaptation, not a claim of browser pixel parity. The guide's upper-right image region was partly obscured by Helium's Restore pages popover and is not credited. The available native-browser capture API provides inline images but no file export, so this URL/time/structure record replaces a website PNG.

No current live Extra Study chart or storage-error transient was observed. Exact chart applicability remains inferred from the official shared-interface description. Those limits are neither live verification nor approved exclusions.

## Manual interaction log

Times below are September15, 2026, UTC. All final rows use product81e4b989 and the corrected namespace unless stated otherwise. Captures are manual Simulator screenshots, not XCUITest attachments. The source/device/fixture above apply to each row.

| IDs and state | Steps and expected behavior | Observed result and evidence |
| --- | --- | --- |
| EXTRA-011, initial candidate, Dark/Accessibility Medium,14:49 to14:51 | Settings, seven touch swipes, Extra Study, Recent Mistakes. Inspect first-save warning, scroll to disabled Submit and bottom controls. Open Subject Details, Done, scroll back and Retry. | Tab bleed was removed and controls were reachable. Subject Details exposed a separate black navigation title on a dark sheet, captured14:51:18 in [03](EXTRA-011-03-subject-sheet-dark-title-gap.png). That title is not accepted. Initial warning/bottom captures01/02 remain local; final05 supplies the corrected-product recovery image. |
| EXTRA-007/011/017, initial candidate, Dark/Accessibility Medium,14:52 | After Retry, scroll to End Session, tap it, dismiss outside the popover, then focus Meaning. Expect field and Submit above the keyboard. | Failed. Almost all Submit pixels were covered by the screen-colored bottom area, and a second observation did not settle clear. [04](EXTRA-007-04-candidate-keyboard-cover-failure.png),14:52:48. No grading pass is inferred from the earlier automated result. |
| EXTRA-007/011, final, Dark/Accessibility Medium,14:55 to14:57 | Fresh partition, same failure flag. Settings to Extra Study, Recent Mistakes. Inspect warning and tabs; Retry, swipe to bottom, End Session, outside dismissal, focus Meaning. | Warning and Retry remain readable, tabs are clear in [05](EXTRA-011-05-final-recovery-dark-axm.png),14:56:35. Retry clears the warning without grading. End Session remains reachable. The repeated keyboard discriminator now shows the whole field and Submit above Done/keys in [06](EXTRA-007-06-final-keyboard-clear-dark-axm.png),14:57:36. |
| EXTRA-007/008/011, final, Dark/Accessibility Medium,14:57 to14:58 | Tap software keys for `room`. Use Simulator I/O > Keyboard > Toggle Software Keyboard to hide and restore keys without intentionally changing field focus. Then tap Submit and Continue. | Draft stays `room`; Submit remains visible in both keyboard states. Hiding keys restores the cover, but the retained Done accessory appears over the Settings tab in this forced Simulator mode. That accessory state is not accepted as clean navigation. Restoring keys clears the answer layout. Explicit Submit gives Correct; Continue focuses an empty Reading field with Submit above the keyboard. |
| EXTRA-008/022/023/024, final, Dark/Accessibility Medium,14:58 to14:59 | Type `he` using software keys, open Kana Chart. Tap あ, inspect `へあ`; tap Backspace, inspect `へ`; Done. | Chart edits do not grade. Done dismisses the sheet, then restores `へ`, software keys and a fully visible Submit. Intermediate dismissal frames were followed by settled observations; they are not counted as persistent failures. |
| EXTRA-008/011/017, final, Dark then Light/Accessibility Medium,15:00 to15:01 | With Reading focused, select Simulator Device > Orientation > Landscape Left. Inspect settled layout. Change Simulator appearance to Light, tap keyboard Done, then swipe the study content to the bottom. Tap End Session and Keep and Exit. | Reading and Submit remain visible above the keyboard in [07](EXTRA-008-07-final-reading-dark-axm-landscape.png),15:00:08. After normal Done, tabs are clear and the final action is reachable in [08](EXTRA-011-08-final-bottom-light-axm-landscape.png),15:00:48. Direct device swipe100,600 to300,600 moved content upward in this orientation. Keep and Exit returns to Settings and preserves the session. The larger-text landscape confirmation clips some explanatory content; full dialog acceptance remains open. |
| EXTRA-008/011, final, Light/Default,15:02 to15:03 | Restore portrait. Relaunch the same partition without the fault flag at Default text. Settings, three swipes, Extra Study. Then Simulator Home and tap the app icon to return. | Ungraded Reading `へ` and progress1/2 restore, with no stale warning or chart. The settled field, Submit and keyboard are visible in [09](EXTRA-008-09-final-restored-light-default.png),15:03:30. Home/return preserves the same draft and clear keyboard layout. |
| EXTRA-008/009/011/012, final, Dark/Default,15:04 to15:05 | Type `ya`, change Simulator appearance to Dark, inspect `へや`, explicitly Submit, then Finish. Switch Today, verify destination, switch Settings, then Back to Practice Modes. | Dark input remains clear; explicit Submit gives Correct. Finish reports one subject/two questions and unchanged SRS in [10](EXTRA-012-10-final-completion-dark-default.png),15:04:55. Both tabs work; Settings restores completion. Back to Practice Modes shows Recent Lessons, Recent Mistakes and disabled empty Burned Items. Redo Lessons was visible but not exercised in this slice. |

Eight durable images retain the separate title gap, rejected candidate and six distinct final states. Initial candidate captures01/02 remain local to avoid duplicating final recovery evidence. No raw source was edited or replaced.

## Automated checks

The unchanged test `WaniKaniUITests.test_extraStudyFixture_kanaChartEditsAndRestoresReadingWithoutGrading` passed on the first candidate: one passed, zero failed/skipped,153.98680698871613 seconds, xcodebuild exit0, result finished14:47:39.019 UTC. Its actual process PID89669 had the fixture arguments and all three guards at14:45:10.031, namespace `extra-kana-test-52FE5A26-886B-433A-B6A6-3ED88C57CBED`. This is only one observed launch, not proof of every test process. The later manual cover failure demonstrates the limits of that pass.

The corrected product's incremental build exited0. Its first focused UI run failed one test, with zero passed/skipped,146.11641001701355 seconds, exit65, finished15:10:06.294 UTC. The failure was line2545, waiting for Correct after the second chart dismissal and immediate Submit tap. Actual process PID95867 had explicit fixture arguments and all three guards at15:07:02.506, namespace `extra-kana-test-BC5090AE-5FC8-4FB1-B695-0688A445AB87`. Only that observed launch is credited.

Failure inspection found a wrong-target tap. The synthesized event used device201,494.8333, while a settled video frame placed Submit near392 and Subject Details near493. The final video frame and accessibility hierarchy show Subject Details open, with the underlying Reading draft `へや` and progress1/2 unchanged. This supports a tap during keyboard-driven layout movement, not a lost grade. The first chart dismissal already waited for the keyboard; the second did not.

Test-only commit `da4ad4235a91115b98e5225ec757165ac83f270c` adds a keyboard-existence wait, full answer/Submit frame checks above the keyboard and Done accessory, and a post-dismissal draft assertion before the final tap. It preserves all earlier checks and final Correct/progress assertions. It does not close the wrong sheet or retry a failed tap. The predicate checks visibility, not a repeated-frame stability guarantee.

The single targeted rerun passed one test, with zero failed/skipped,137.09029495716095 seconds, exit0, finished15:16:18.975 UTC. Actual PID98003 had explicit fixture arguments and all three guards at15:14:03.929, namespace `extra-kana-test-66225EFC-CC44-4787-9805-A196A243BDA5`. This again credits one observed launch only. The complete quiet log, result summary and test tree were read. Manual product evidence remains valid because app code and the bd9a717d debug-dylib hash did not change after81e4b989. The pass supports the scoped journey; it does not erase the earlier failure or prove visual/VoiceOver acceptance.

Exact local logs/result bundles are retained under `.local/project-ops/extra-study-tab-contrast/`, including `extra-tab-ui`, `extra-tab-keyboard-build`, `extra-tab-final-ui` and `extra-tab-ready-ui`. Exported failure video, event and hierarchy remain there as automated diagnostic evidence, not manual screenshots. The existing local-scheme target-order warning remains recorded. No assertion was weakened, new label-only test added, clean build/full suite run or accessibility audit claimed.

## Remaining gaps

Spoken VoiceOver could not be validated through the available app accessibility tree, which exposed Simulator chrome but no app elements. Numeric contrast, other devices, older runtimes, opposite landscape, complete hardware-keyboard behavior and all confirmation-dialog content remain unverified. The separate dark Subject Details title, landscape confirmation clipping and forced-keyboard-hidden Done accessory need follow-up. No claim is made that the title or accessory was introduced by this change. The source has no changes to those controls, but an exact prior-product reproduction has not isolated their cause.

The scoped cover repair and sampled interactions do not establish complete EXTRA-007/008/011/012/017 or chart parity. No exclusions or inventory verdict promotions are granted. Independent source/evidence review found no blocking issue and confirmed all eight images match raw captures without visible private data. The reviewer also confirmed the automated wrong-target evidence and the need to wait for post-chart input layout; the targeted rerun outcome remains separate.

## Technical Analysis

AppScreen's existing cover uses the measured bottom safe-area inset and ignores hit testing and accessibility. Enabling it unconditionally on Extra Study hid content above the keyboard because that inset is not always the tab-bar region. The final screen-local state removes the cover on keyboardWillShow and restores it on keyboardDidHide. It does not equate input focus with keyboard visibility, so focusing with a hardware keyboard does not automatically remove tab protection. The existing keyboardDidShow scroll request remains intact. This is presentation state only; no draft, queue, persistence, account or transport contract changed.
