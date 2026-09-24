# Protected legacy Extra Study recovery

EXTRA-017/011: a typed fixture now exposes an unresolved older session without overwriting existing data. Manual inspection reproduced a clipped permanent-loss warning at larger text in landscape. The repair replaces only that confirmation with a scrollable sheet and explicit Cancel. The committed app passed the scoped manual retention, cancellation, discard and relaunch checks below. This packet does not certify full Extra Study parity.

## Scope and setup

Fixture/source checkpoint: `1374ad18dc3623baa38535d9d51eba19ab186e1b`, based on accepted `07613444e6219e5d7b8231e2f6d3bfd16d12ed86`. The explicit `-FixtureExtraStudySessionLegacyUnresolved` selector seeds a typed ID-only one-subject Recent Mistakes session only in an empty run-scoped fixture store. A one-time marker prevents reseeding after discard or after an existing session prevented the seed. Production factories, persistence schema and transport policy are unchanged.

Acceptance checks: preserve existing current/pending/corrupt sessions; retain protected progress through Retry, cancellation and relaunch; require explicit confirmation before discard; prevent reseeding after discard; expose the complete warning and reachable choices in the sampled appearance/text/orientation states; compare retention semantics with the rendered official guide without any live mutation.

Device: owned iPhone 17 Simulator, iOS 26.0.1 (23A8464), `03AE9899-0254-48ED-A8CA-EB3A848AB955`. One owner-authorized user-scoped CoreSimulator service restart recovered startup; no device was erased. Old devices and fixture namespaces were retained. Recovery itself is not product acceptance.

All manual app launches use explicit UITesting, FixtureAccount, FixtureAccountAuthenticated, activeMidLevel, UITestingInitialSettings and the legacy selector, plus these verified actual-process guards:

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-legacy-manual-20260923
```

No manual launch uses a reset flag. Baseline installed/build debug-dylib SHA-256: `b78175946320aef5de4e9270a9e920f295145838fde1e1fcf54f508ca7664679`. Actual baseline processes 69720 (Default) and 70179 (Accessibility Medium) had the required argv/environment before interaction. Screenshots below are raw synthetic manual Simulator captures, not automated-test screenshots. Times are UTC.

## Baseline manual evidence — September 23

| State / time | Controls and expected behavior | Observed result |
| --- | --- | --- |
| EXTRA-017/011, Light/Default, 23:54–23:55 | Four upward Settings touch swipes, Extra Study. Read the protected session; tap Try Loading Again. | Older Recent Mistakes/1 subject and preservation explanation remain; no new mode can overwrite progress. Retry returns to the same protected state. [01](EXTRA-017-01-protected-light-default.png). |
| EXTRA-017/011, Light/Default, 23:55 | Tap Discard Saved Session, inspect consequences, tap outside to cancel. | Popover shows complete warning and destructive action but no visible Cancel. Outside dismissal preserves the one-subject session. This is cancellation by dismissal, not a Cancel-button pass. [02](EXTRA-017-02-confirmation-light-default.png). |
| EXTRA-017/011, Dark/Accessibility Medium, 23:56–23:57 | Terminate/relaunch same namespace, seven Settings swipes, Extra Study, upward swipe to actions. | Protected one-subject state survives; explanation and actions are reachable by scrolling. [03](EXTRA-017-03-restored-dark-axm.png). |
| EXTRA-017/011, Dark/Accessibility Medium, 23:57–23:58 | Open confirmation in portrait, then Device → Rotate Left while it is open. | Portrait is readable [04](EXTRA-017-04-confirmation-dark-axm.png). Landscape clips the end of the loss warning while Discard remains visible [05](EXTRA-017-05-clipped-confirmation-dark-axm-landscape.png). A subsequent attempted touch swipe dismissed the popover; it did not prove the warning scrollable. Protected progress remained. |

## Automated evidence

These focused results are separate from manual acceptance. Raw logs/result bundles remain local under `.local/project-ops/extra-study-protected-legacy/`; summaries and exact outcomes are recorded here without machine/account data.

- `contracts-execution-20260923.xcresult`: September 23 23:51:49.109, exit 0, three Swift Testing methods/four executions passed, zero failed/skipped. Covers Cancel/discard/root reconstruction; preserving an existing current session and no skipped seed after discard; pending-write and corrupt/quarantine preservation; no reseed after explicit store reset. Actual host 69040 had all guards and the generated host namespace `native-unit-tests`; each contract uses a separate UUID namespace. The corrupt path permits normal quarantine, not zero storage mutation. Store reset is not a manual UI Retry Save test.
- `strict-recovered-20260923.xcresult`: September 23 23:53:09.971, exit 0, one actual-root admission test passed, zero failed/skipped. Exercises every typed fixture root factory and asserts no real credential reads, production dependencies or unexpected external requests. Actual host 69562 had all guards and `canonical-extra-legacy-strict-20260923`.
- `legacy-confirmation-red-20260923.xcresult`: September 24 00:00:41.984, exit 65, one UI test failed, zero passed/skipped; duration 26.129738 seconds. Exact failure: `Recovery must expose an explicit non-destructive choice.` The test reached larger-text landscape and found no Cancel. This is not an automated clipping measurement. Actual host 71076 had all guards and a unique `extra-legacy-ui-` namespace.
- `legacy-confirmation-green-20260924.xcresult`: September 24 00:02:45.006, exit 0, one UI test passed, zero failed/skipped; duration 52.299577 seconds. Actual host 71574 had all guards and a distinct fixture namespace. Independent review then strengthened the test to require sheet disappearance after Cancel/Discard and scope the destructive action to that sheet; the reviewed-source result follows.
- `legacy-confirmation-reviewed-20260924.xcresult`: September 24 00:04:40.389, exit 0, one strengthened UI test passed, zero failed/skipped; duration 55.468214 seconds. Actual host 71969 had all guards and a distinct fixture namespace. Cancel and confirmed Discard each dismiss the sheet; cancellation survives relaunch, and confirmed discard remains cleared after another relaunch.

No full suite or clean final build is claimed. Earlier interrupted startup and zero-test attempts remain recorded in the local acceptance log; they are not passes. The saved Debug build compiled the contracts before execution. Focused outputs, summaries and test trees were read completely.

## Final manual evidence, September 24

Product `2374da153b44ffcb0579ccc17f2a0ca766251c0b`, same device and retained manual namespace. The Mac-lock interruption ended at approximately 00:08; fresh Computer Use showed the app. Actual process 72384 still had the required fixture argv and guards. The Simulator window was rotated relative to its portrait content after the earlier test reset; Device → Rotate Right restored the portrait window before testing. No build or data reset was needed.

| State / time | Exact interaction | Observed result |
| --- | --- | --- |
| EXTRA-017/011, Dark/Accessibility Medium, 00:09–00:10 | Seven Settings touch swipes, tap Extra Study, swipe upward to actions, tap Try Loading Again. | Same older Recent Mistakes/1 subject remains protected. Retry does not discard it or reveal new modes. |
| EXTRA-017/011, Dark/Accessibility Medium, 00:10–00:11 | Tap Discard Saved Session, read the sheet, Device → Rotate Left. Tap Cancel in landscape. | Full loss warning, trash-marked destructive action and explicit Cancel are readable in portrait [06](EXTRA-017-06-fixed-dark-axm-portrait.png), 00:10:47, and landscape [07](EXTRA-017-07-fixed-dark-axm-landscape.png), 00:11:21. Unlike baseline05, the warning ends visibly with answer progress. Cancel closes the sheet and preserves the protected state. |
| EXTRA-017/011, Dark/Accessibility Medium, 00:11–00:12 | Rotate Right, swipe to actions, reopen the sheet, swipe its grabber downward. | Interactive dismissal closes the sheet without removing the protected one-subject session. Both explicit and gesture cancellation were exercised. |
| EXTRA-017/011, Dark/Default, 00:13–00:14 | Terminate/relaunch same namespace at default text. Four upward Settings swipes and one shorter downward correction, Extra Study, Discard Saved Session. | The one-subject state survived cancellation and relaunch. Full warning and both choices are readable at default text [08](EXTRA-017-08-fixed-dark-default.png), 00:14:12. Actual new process 73930 had all required argv/guards before interaction. |
| EXTRA-017/011, Light/Default, 00:14–00:15 | Change only Simulator appearance while the sheet is open. Read the sheet, tap Cancel, inspect retained state. Reopen, then tap the sheet's Discard Saved Session. | Light warning/actions remain readable [09](EXTRA-017-09-fixed-light-default.png), 00:14:30. Cancel preserves one subject; only confirmed Discard removes recovery and restores the mode list. Recent Lessons and Recent Mistakes are available; Burned Items is empty/disabled. |
| EXTRA-017/011, Light/Default, 00:15–00:16 | Terminate/relaunch same namespace with the legacy selector still enabled. Three Settings swipes, Extra Study. | No legacy session is reseeded. The same mode list appears with Recent Lessons 1 of 1, one Recent Mistake, Burned 0 of 0 [10](EXTRA-017-10-no-reseed-light-default.png), 00:16:32. Actual process 74387 had all required argv/guards before interaction. No mode was started. |

Five final captures answer distinct questions: larger-text portrait, the repaired landscape failure, Dark/Default, Light/Default, and no reseed after relaunch. The five baseline captures preserve the original interaction and failure rather than presenting them as final passes. The current namespace's network-policy violation marker was absent at 00:16:32.407. This supports the process guards, not an exhaustive network claim. The deliberately discarded data was only the synthetic legacy fixture; the seed is not recoverable in this namespace, while all older namespaces remain intact.

No keyboard is needed in this recovery flow. Touch actions, scrolling, rotation, cancellation and process restoration were exercised. Baseline native accessibility labels exposed the warning/actions and the destructive-action hint; the final Computer Use tree exposed only Simulator chrome. The Simulator Features menu at 00:16–00:17 showed no VoiceOver control. Spoken VoiceOver and final runtime semantic reading therefore remain unverified, not failed or implicitly passed. This observation does not prove that every possible host accessibility tool is unavailable.

## Website comparison

The [official public Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) was observed through Helium Incognito Computer Use before this journey at September 23 23:51–23:52. The rendered white prose page and three-mode widget explain optional practice, unfinished-item retention, category rollover and changing counts. Retaining unavailable legacy data preserves that intent. The guide does not depict a legacy-data recovery confirmation and says ordinary progress cannot be manually reset; local compatibility Discard is a documented native extension, not website manual-reset parity or live verification.

The same guide was re-observed through rendered Helium Computer Use after the repaired manual journey at September 24 approximately 00:17. The visible retention paragraph and three-mode widget remain the reference. Native Retry/Cancel/relaunch keep unfinished data; the warning makes the local compatibility exception explicit. The native sheet adapts the warning to iPhone text size and orientation, but cannot be called a visual match for a website dialog that was not observed.

The browser supplied inline screenshots without a documented file-export API. This URL/time/structure record is the durable website reference; no stored website PNG is claimed. No owner account surface, live quiz, setting, credential or mutation was accessed.

## Technical Analysis and remaining gates

The existing confirmationDialog constrained the larger-text warning in landscape. The replacement uses the existing native scrollable-sheet pattern, unchanged warning text, destructive styling, an explicit Cancel and the same guarded ViewModel actions. Binding-driven dismissal cancels permission; only the confirmed action clears the protected session. No queue/store/domain behavior changes in the layout repair.

Independent source review found no product blocker and requested the test-targeting/dismissal strengthening above. All five baseline images were independently inspected and contain no private data.

Repair committed locally as `2374da153b44ffcb0579ccc17f2a0ca766251c0b`. A committed-source incremental build completed exit 0 (existing manual-target-order warning, not a clean/full-suite claim). Installed/built debug-dylib SHA-256 matched: `96cc43f662666459927d8ed936b9ca143fcf32721bf89cd23e1ce1473e6a6b90`. Manual launch 72384 used the same retained namespace, explicit fixture argv and all three verified guards at Dark/Accessibility Medium.

At September 24 approximately 00:06 UTC, the first candidate Computer Use check reported the Mac locked and automatic unlock unsuccessful. No candidate interaction occurred before that interruption. Fresh Computer Use at 00:08 showed the Mac available, and the retained process supplied the manual evidence above. No lock bypass or additional service restart occurred.

The sampled recovery journey passes functional and visual checks. Independent review inspected the final five captures and packet, finding no material visual, privacy or evidence issue. Spoken VoiceOver, final runtime semantic reading, numerical contrast, every appearance/text combination, other recovery states and whole-item parity are not accepted by this packet. Exact live recovery rendering is unobserved; no live mutation was attempted. Whole EXTRA-017/011 verdicts remain partial, with no exclusions or blanket promotion.
