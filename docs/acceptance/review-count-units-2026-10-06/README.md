# Review count units: independent manual probe

Scope: REVIEW-016/017, singular question and Wrap Up labels, incorrect retry and completion. Both full inventory items remain partial. This packet records a working label improvement and two remaining counter/transition concerns; it does not certify full Reviews parity.

## Provenance and boundary

October 6, 2026, 11:39–11:43 EDT (15:39–15:43 UTC). Dedicated clone `6477733E-EFE8-47A0-B003-E122FE2F4E22`, WaniKani Review Count QA 20261006, iPhone 17, iOS 26.0.1 / 23A8464, portrait. The source device `67109B9F-D2FE-42FD-83E0-92AAE86306DD` remained shut down. No device erase, shared-service reset, or old namespace mutation.

Installed product commit `a7e41ea02ee468b2b1af9ed0337674699dc6d4dc`; evidence branch starts at `45107fb76d78e585df28ae8ee4ab85bf8ea56a98`, whose subsequent change is test-plan-only. Reused installed app, no new build/install/test execution. The installed dylib SHA-256 was independently checked: `a15913ae42feba3399e5979c2aaa2d862021559861d7c111d8656c948ee45695`.

Fresh namespace `review-count-single-manual-20261006`, explicit `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -FixtureReviewSingleRadical`. PID 22707 used `UICTContentSizeCategoryL`; same-namespace relaunch PID 23169 used `UICTContentSizeCategoryAccessibilityM`. Actual process arguments and allowlisted environment fields were checked before interaction for both: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, expected `WANIKANI_UI_TEST_RUN_ID`. The cloned installation's executable/container lookup resolves to the source device's app bundle path; the explicit target UDID, booted-device list and named Simulator window confirmed the clone was used.

This is the dedicated legacy single-radical Speech probe (assignment 51 / subject 151), not the coherent twelve-item account. Today remains its independent seeded dashboard; no Today count delta is credited. The copied `account-coherence-manual-20261006` roof draft was never opened or submitted.

## Acceptance checks and manual log

Manual CUA accessibility clicks/typing and one dedicated Simulator tab tap performed these interactions. Screenshots were captured afterward with `simctl io screenshot`; none are automated-test screenshots.

| ID / time (EDT) | Steps and controls | Expected / observed | Evidence and result |
| --- | --- | --- | --- |
| REVIEW-016, 11:40 | Launch Light/Default; Today Reviews action → radical 言; tap Wrap Up. | Initial label `1 question left`; Wrap Up changes to Cancel Wrap Up, AX value `1 review remaining`. Both units singular and readable. | [01](REVIEW-016-01-singular-wrap-light-default.png), 11:40:49. Pass for singular labels. |
| REVIEW-016, 11:40–11:41 | Switch clone to Dark; click meaning field, type `banana`, tap Submit. | Incorrect feedback with correct answer Speech and Undo/Next. Wrap Up stays one review. Header instead says `2 questions left` despite only one future retry. | [02](REVIEW-016-02-incorrect-dark-default.png), 11:41:12. Requeue feedback works; remaining-count concern recorded below. |
| REVIEW-016, 11:41–11:42 | Tap Next → same radical retry, `1 question left`. Terminate/relaunch same namespace with Accessibility Medium; open Reviews. | Retry and enabled Wrap Up restore; AX still `1 review remaining`. Type `Speech`, explicitly show keyboard with Cmd+K. Header, field and Submit remain visible without overlap. | [03](REVIEW-016-03-retry-keyboard-dark-accessibility-medium.png), 11:42:11. Pass for restoration and keyboard reachability. |
| REVIEW-016/017, 11:42 | Tap Submit → Correct Speech; tap Next while Wrap Up enabled. App returns to Today. Tap Reviews tab at device (131,820). | Wrap Up return occurs, but accepted Correct Speech feedback is retained with `1 question left`, no Undo and another Next. | Inline CUA screenshot/AX. Transition/count concern, not a clean completion claim. No new answer typed or duplicate submission requested. |
| REVIEW-017, 11:42 | Tap retained Next again. | Reviews cleared, Answers 2, Correct 1, Incorrect 1, Items 1; disabled Wrap Up, Return to Today and Open Extra Study controls visible. | [04](REVIEW-017-04-completion-dark-accessibility-medium.png), 11:42:53. Completion totals pass for this fixture. Completion destination buttons were not tapped. |

The first batched Cmd+K attempts did not visibly show a keyboard; only the later standalone Cmd+K with observed key elements and screenshot is counted as a keyboard check. Correct/incorrect feedback, Next, Wrap Up, and keyboard entry were manually exercised. Undo was visible but not exercised in this slice.

## Final official comparison

At 11:43 EDT, opened a new Helium Incognito tab to [the official Reviews widget guide](https://knowledge.wanikani.com/widgets/reviews/) and inspected its rendered page and accessibility content. The prior public Part tab was preserved. The cyan knowledge header, white article, Reviews heading and illustrated 15-item badge / Start Reviews card were visible. The guide explains due-item totals and optional Apprentice priority totals. Native use of separate question and whole-review units clarifies that distinction, but this guide does not demonstrate the live session's incorrect-feedback counter, Wrap Up transition or completion layout. Those website states remain unobserved; no live lesson/review was started.

Browser capture was inspected inline, with no durable export through the documented native CUA API; this URL/time/structure record is the retained reference. No browser setting, account action, external submission or credential operation occurred. Public guide comparison does not prove authenticated review-page parity.

## Accessibility, appearance and remaining findings

- Light/Default initial prompt, Dark/Default incorrect feedback, and Dark/Accessibility Medium retry/keyboard/completion were inspected. These are representative states, not a complete appearance cross-product. Text and tested controls remained readable and reachable in portrait; no numerical contrast measurement or rotation test.
- AX exposes question units, Wrap Up's whole-review remaining value, answer field and action labels, and completion statistics as label/value pairs. Spoken VoiceOver was not observed. The earlier same-runtime menu inspection found no VoiceOver control; this slice did not alter host accessibility settings or claim a speech pass.
- REVIEW-016 remains partial: incorrect feedback counts the already-graded current question plus its queued retry as two; correct accepted feedback also retains one until advancing. These observed values need semantic/calculation review and a final manual recheck if repaired.
- REVIEW-017 remains partial: Wrap Up returns to Today, then reopening Reviews exposes accepted feedback requiring another Next before the completion summary. The final summary itself correctly separates two answers from one item.
- All grading/submission was confined to the explicitly guarded local fixture. No owner-account mutation occurred. No XCUITest or automated test was run by this reviewer. Root's separate focused tests are not counted as manual evidence.
- Exclusive UI/Xcode/Simulator lease released at 15:43 UTC. Clone left booted at Dark/Accessibility Medium completion in PID 23169; all namespaces preserved.

## Capture integrity

All four unmodified 1206×2622 device captures were opened and inspected after saving. Only synthetic study content appears.

| File | SHA-256 |
| --- | --- |
| REVIEW-016-01-singular-wrap-light-default.png | `278e9f0dd94f2b19c9ff7090eb596ccd6695a171012b90efe2bc3b4a2d17fc6a` |
| REVIEW-016-02-incorrect-dark-default.png | `43aa352548960891d0ec5a4c7020f82d88129a5810d2d34190db66fd275684a4` |
| REVIEW-016-03-retry-keyboard-dark-accessibility-medium.png | `c7b2f0aba266eca0ab085eb3da3ade10e245a6b2b0873495dc9ae32a0c11a064` |
| REVIEW-017-04-completion-dark-accessibility-medium.png | `c8996d753ae8df8f0385e732ed2e803168e3c197c518640a97b8520a7edb9720` |

## Technical Analysis

Problem: the old unqualified count hid the difference between questions and whole reviews. Explicit units now render correctly, but manual wrong-answer and accepted-feedback states expose remaining semantic ambiguity in the underlying count and Wrap Up transition.

Result: evidence-only commit; four captures and exact steps preserve the successful singular labels, retry restoration and completion totals alongside those open findings. No product code or inventory verdict changed.
