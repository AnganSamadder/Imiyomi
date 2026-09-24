# Unreadable Extra Study recovery

EXTRA-014/011. Manual inspection found a clipped reset warning at Accessibility Medium in landscape. Commit `394511ced972bb6dada3152b6454893f6317a520` replaces that confirmation with a scrollable sheet and explicit Cancel. The scoped manual checks below passed. Full Extra Study parity and spoken VoiceOver remain unverified.

## Setup and safety

Base `506804087b6742b0abefffe779ed786a6e41ce57`. Owned iPhone 17 Simulator, iOS 26.0.1, build 23A8464, device `03AE9899-0254-48ED-A8CA-EB3A848AB955`. All times below are September 24, 2026 UTC. Raw Simulator screenshots record manual interactions, not XCUITest interactions. Landscape captures retain the Simulator's portrait-oriented pixel buffer; the Computer Use window displayed them in landscape.

The existing `-FixtureExtraStudySessionCorrupt` selector seeds invalid local session bytes once per isolated namespace. Manual runs use `canonical-extra-corrupt-manual-20260924`, explicit UITesting, FixtureAccount, FixtureAccountAuthenticated, activeMidLevel and UITestingInitialSettings arguments. No reset flag is used. Before interaction, actual processes 76502, 9267, 9979 and 10524 each had these verified guards:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-corrupt-manual-20260924
```

76502 used the accepted baseline product. 9267 used the committed repair at Dark/Accessibility Medium; 9979 used default text, and 10524 verified the final same-namespace relaunch. Committed-source incremental build exited 0 with the existing manual-target-order warning. Built and installed debug-dylib SHA-256 matched `8f12d81cee9b5ffb86e2b5fe497ba56a2cbdf0208279093be13314577e1086ee`. No full clean build or full suite is claimed.

The confirmed reset removed only synthetic quarantined data. That seed is not recoverable in this namespace; old namespaces and devices remain intact. No production credential, account page, private endpoint or live mutation was used. The current namespace's network-policy violation marker was absent at 03:33:06. Marker absence supports the process checks, not an exhaustive network proof.

## Manual interaction log

Expected behavior: preserve unreadable data and block new sessions until explicit reset; make consequences and cancellation reachable; retain cancellation across relaunch; avoid reseeding after confirmed reset. Every row covers EXTRA-014/011 on the device and fixture above. Keyboard input is not part of this recovery flow.

| Time / source / state | Navigation and controls exercised | Observed result and evidence |
| --- | --- | --- |
| 03:17–03:18, baseline 50680408, Dark/Accessibility Medium | Seven upward Settings touch swipes, tap Extra Study, tap Reset Saved Session, inspect portrait, Device → Rotate Left. | Recovery preserves unreadable data [01](EXTRA-014-01-unreadable-dark-axm.png), captured 03:18:07. Portrait warning fits but has no visible Cancel. Landscape clips the warning while Reset remains visible [02](EXTRA-014-02-clipped-confirmation-dark-axm-landscape.png), 03:18:33. No reset performed. |
| 03:26–03:27, repair 394511ce, Dark/Accessibility Medium | Relaunch same namespace; seven Settings swipes, Extra Study, Reset Saved Session. | Recovery remains present. Complete explanation and both choices fit in portrait [03](EXTRA-014-03-fixed-dark-axm-portrait.png), 03:27:08. |
| 03:27–03:28, repair, Dark/Accessibility Medium | Rotate Left while sheet is open. Read warning and tap Cancel. The first tap used landscape coordinates against a portrait pixel buffer and had no effect; the mapped tap reached Cancel. | Entire warning and both actions remain readable [04](EXTRA-014-04-fixed-dark-axm-landscape.png), 03:27:29. Cancel dismisses the sheet and retains recovery. No geometry pass is inferred from the first missed tap. |
| 03:28–03:29, repair, Dark/Accessibility Medium | Rotate Right, reopen confirmation, swipe its grabber downward. Scroll to modes and tap dimmed Recent Mistakes. | Gesture dismissal retains unreadable data. Mode tap does not start a session; all modes remain dimmed [05](EXTRA-014-05-blocked-modes-dark-axm.png), 03:29:13. |
| 03:29–03:30, repair, Dark/Default | Terminate/relaunch same namespace with default text. Three Settings swipes, Extra Study, Reset Saved Session. | Recovery survives cancellation and process interruption. Full warning and choices remain readable [06](EXTRA-014-06-fixed-dark-default.png), 03:30:50. |
| 03:30–03:31, repair, Light/Default | Change only Simulator appearance with sheet open. Read, tap Cancel, verify recovery, reopen, tap sheet's Reset Saved Session. | Light text/actions remain readable [07](EXTRA-014-07-fixed-light-default.png), 03:31:03. Cancel preserves recovery; only explicit Reset removes it and enables populated modes. |
| 03:31–03:32, repair, Light/Default | Terminate/relaunch same namespace with corruption selector still enabled. Three Settings swipes, Extra Study. | Recovery does not reseed. Recent Lessons 1 of 1 and Recent Mistakes 1 are available; empty Burned Items remains dimmed [08](EXTRA-014-08-no-reseed-light-default.png), 03:32:28. No mode was started. |

The layout uses Dynamic Type text, a heading trait, native buttons, a trash symbol and at least 44-point action-label height. These are static implementation observations. Computer Use exposed only Simulator chrome during final app inspection. The Features menu at 03:32 showed no VoiceOver control. Spoken VoiceOver, final runtime semantic reading and numerical contrast remain unverified; this does not establish that all accessibility tooling is unavailable.

## Focused automated evidence

Exact test: `WaniKaniUITests/test_extraStudyFixture_corruptRecovery_requiresExplicitResetAndNeverReseeds()`. Tests use independent UUID namespaces, not the manual namespace. Full quiet logs, summaries and test trees were read. Raw bundles remain local under `.local/project-ops/extra-study-corrupt-recovery/`.

| Result bundle | Exact result | Meaning |
| --- | --- | --- |
| `confirmation-red-20260924.xcresult` | Exit 65; 1 failed, 0 passed/skipped; 29.631590 seconds; finished 03:21:06.608 | Expected failure: `Recovery must expose an explicit non-destructive choice.` Actual app process 7870 had explicit fixture argv and all guards. This is a Cancel regression, not automated clipping measurement. |
| `confirmation-green-20260924.xcresult` | Exit 0; 0 tests; result unknown; finished 03:22:13.555 | Not a pass. Runner launched but selected no tests. The compiled method existed; the old generated scheme configuration retained an unrelated historical keyboard-test selector. |
| `confirmation-targeted-20260924.xcresult` | Exit 0; 1 passed, 0 failed/skipped; 48.521890 seconds; finished 03:24:59.484 | A fresh local-only scheme exercised the unchanged focused test. Actual app process 8845 had all guards. Cancel dismisses the sheet and preserves blocked modes through relaunch; confirmed reset dismisses it and enables modes; a further relaunch does not reseed corruption. |

The zero-test run prompted one targeted configuration retry, not a service reset or weakened assertion. Existing ViewModel corruption tests were inspected but not rerun. Production factories, storage schema and network dependencies did not change.

## Official website comparison

The [public Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) was observed through rendered Helium Incognito Computer Use before implementation at approximately 03:19 and after final manual validation at approximately 03:32. Its white prose page and three-mode widget describe optional practice and progress retained across closing. It also says ordinary progress has no manual reset. This is a public reference with no account prerequisites.

Native cancellation and relaunch preserve the retention intent. Resetting quarantined, unreadable native storage is a recovery extension, not an implementation of ordinary website progress reset. The guide does not depict that error or its confirmation. Consequently this packet proves the local fixture interaction and repaired native layout, not exact live-dialog visual parity. The scrollable sheet preserves the warning, action priority and explicit choice on iPhone.

Browser screenshots were displayed inline; the available native Computer Use API has no documented file-export operation. This URL/time/structure record is the durable reference, not a claimed stored website PNG. No live lesson, review, setting or account mutation was attempted.

## Technical Analysis and limits

The system confirmation popover clipped its consequence text in the observed larger-text landscape state. The replacement is a large scrollable sheet with unchanged warning text. Cancel and interactive dismissal only clear the view-owned presentation Boolean. Only the sheet's destructive action calls the unchanged, corruption-guarded `resetCorruptSession()` method. No queue, repository, persistence, factory or root-navigation behavior changed.

Independent review inspected the source, test, all eight captures and this report. It found no source, visual, privacy or evidence blocker. Functional and visual checks pass only for the sampled recovery journey. Whole EXTRA-014/011 remain partial; no exclusion or blanket promotion is authorized. Exact official corruption UI, spoken VoiceOver, runtime semantic inspection, numerical contrast, untested appearance/text/device combinations and full parity remain open.
