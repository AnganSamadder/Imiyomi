# Extra Study input reveal

Scoped repair evidence, not full Extra Study parity. Existing requirement verdicts remain partial. The newly recorded Kana Chart gap is missing.

Branch `fix/ios-extra-study-input-reveal`, base `a6e4c7b688fd5583c2c77ed3985cf9c7ba346d37`, product `ab0a67ba`. All observations occurred September 14, 2026, on an isolated iPhone 17 Simulator, iOS 26.0.1, build23A8464, with the synthetic active-mid-level fixture. No live account session, lesson, review or mutation was used.

## Technical Analysis

Problem: after Room meaning was accepted, Reading's Submit button remained partly beneath the keyboard's Done control. During meaning entry, AppScreen cleared its string target and a draft callback restored that same target in the same update. Later focus and keyboard events passed their guards but assigned an unchanged value, so no new scroll occurred.

Solution: Extra Study now sends the existing immutable `AppScreenScrollRequest` value for answer and completion reveals. Each event has a distinct identity; the consumer does not clear caller state. Four lines changed in ExtraStudyView. Focus cancellation, scene/session/persistence guards, answer evaluation and storage behavior are unchanged. Temporary instrumentation was removed before the final build and manual checks.

## Official website comparison

Helium Computer Use observed the rendered [Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) at23:03UTC and again after implementation at23:29UTC. Public page, no account prerequisite. The page presents an Extra Study heading, optional-practice explanation and illustrated Recent Lessons, Recent Mistakes and Burned Items actions. Lessons/Burned display remaining-of-total counts; Mistakes displays a recent-mistake count. The accompanying text describes retaining unfinished items and making a category available again after completion.

Sequential comparison with native mode selection, resumed Reading and captures08/09 confirms these scoped labels, practice semantics and navigation outcomes. Native adaptations are stacked mode cards, separate subject/question/answer controls, a platform keyboard and a completion card. Practice feedback does not submit a Review or change SRS. A one-item fixture confirms rollover, not randomized ordering among multiple items.

This is guide-based comparison, not live quiz verification. No live session was entered. The guide does not expose its loading/error states or current live Extra Study Kana Chart behavior. The public Typing in Japanese guide previously observed through Helium demonstrates Kana Chart insertion, hints and Backspace for Lesson Quiz/Reviews. Its applicability to Extra Study follows the shared-quiz description and still needs a safe direct reference. The native Extra Study screen exposes no chart; [EXTRA-022 through EXTRA-025](new-requirements.json) separately record access, insertion, Backspace and hint gaps with that observation limitation.

Website images were displayed through Computer Use but not saved: the available native-app screenshot API did not expose a durable file-save operation. URL, observation time, visible structure and limitations are preserved here. This is not a claim of mobile website, live completion or transient-state coverage.

## Manual Simulator log

All final rows use product `ab0a67ba`, the device/runtime above and active-mid-level data. The installed debug-dylib SHA-256 was `bd108bad8db8c513ab865de3f08bf18e6bce5e6712538d7e1a402a5bef670e09`. Actual manual processes carried fixture/authenticated arguments plus UI-testing, deny-all-network and unique run-namespace environment fields before interaction. The final namespace was reused only for deliberate restoration. No network-policy violation marker existed at23:28UTC.

| State ID / parent | Time UTC, appearance | Exact navigation and controls | Expected and observed result | Screenshot |
| --- | --- | --- | --- | --- |
| EXTRA-008-baseline / EXTRA-008,011 | 23:04–23:06, Light/Default | Accepted base app: Today→Settings→three touch swipes→Extra Study→Recent Mistakes→software keys `room`→Return→Correct→Continue. No subsequent scroll/refocus. | **Failed.** Settled Reading Submit overlaps Done. | [01](EXTRA-008-01-baseline-reading-overlap.png) |
| EXTRA-008-trace / EXTRA-008,011 | 23:10–23:12, Light/Default | Same path in a fresh diagnostic fixture, starting Settings. Capture before Home flushes the buffered trace. | **Failed.** Same overlap with structural instrumentation. Not final product evidence. | [02](EXTRA-008-02-traced-reading-overlap.png) |
| EXTRA-008-transition-default / EXTRA-007,008,009,011 | 23:19–23:20, Light/Default | Settings→three touch swipes→Extra Study→Recent Mistakes→visible software `room`→Return→Correct→Continue. | **Scoped pass.** Reading automatically settles with full subject, question, input and Submit clear of Done. No rescue action. | [03](EXTRA-008-03-final-light-default-transition.png) |
| EXTRA-008-focus-return / EXTRA-008,011 | 23:20, Light/Default | Software `heya`→`へや`; accessory Done; inspect dismissed keyboard; tap unchanged field to refocus. | **Scoped pass.** Done does not grade Reading; same draft and full Submit return automatically. | Capture03 records the same final layout, not these interactions by itself. |
| EXTRA-008-landscape-default / EXTRA-008,011 | 23:21–23:22, Dark/Default | Switch Dark; explicitly select Landscape Left, Landscape Right, then Portrait with keys visible. | **Scoped pass.** Both settled landscape layouts retain the ungraded draft and separate all study controls from keyboard/Done. Portrait returns clear. An immediate appearance frame omitted the glyph; settled rotated/restored states show it. | [04](EXTRA-008-04-final-dark-default-landscape-left.png), [05](EXTRA-008-05-final-dark-default-landscape-right.png) |
| EXTRA-015-restoration / EXTRA-008,015 | 23:22–23:24, Dark/Accessibility Medium | Terminate; relaunch same fixture namespace with explicit larger-text override; Settings→seven touch swipes of varying length→Extra Study. | **Scoped pass.** Reading restores `へや`, focuses automatically and keeps full Submit above Done. Larger text is visibly applied. | [06](EXTRA-008-06-final-dark-axm-restored.png) |
| EXTRA-008-appearance-axm / EXTRA-008 | 23:24, Light/Accessibility Medium | Switch Light while the restored Reading field has focus. | **Scoped pass.** Draft, subject identity and full controls remain readable and clear. | [07](EXTRA-008-07-final-light-axm-restored.png) |
| EXTRA-012-completion-reveal / EXTRA-009,012,018 | 23:24–23:25, Light/Accessibility Medium | Software Return accepts `へや`; inspect Correct; tap Finish from the current answer-card offset. | **Scoped pass.** Completion automatically reveals one completed subject/two questions, unchanged-SRS explanation and actions. No rescue scroll. | [08](EXTRA-012-08-final-light-axm-completion.png) |
| EXTRA-011-mode-return / EXTRA-011,016 | 23:25, Light/Accessibility Medium | Tap Back to Practice Modes; inspect header and mode actions; tap Recent Mistakes again. | **Scoped pass.** Mode list restores its top and a new Room Meaning question opens. One-item rollover only; no multi-item shuffle claim. | [09](EXTRA-011-09-final-light-axm-mode-return.png) |
| EXTRA-008-transition-axm / EXTRA-007,008,009,011 | 23:26, Light/Accessibility Medium | In the new cycle, visible software `room`→Return→Correct→Continue. | **Scoped pass.** Reading automatically settles clear without rescue input. | [10](EXTRA-008-10-final-light-axm-transition.png) |
| EXTRA-015-background-edit / EXTRA-008,015 | 23:27, Light/Accessibility Medium | Type `heya`; Home→verify Springboard→tap app icon; Backspace→`y`→`a`; select Landscape Left. | **Scoped pass.** Ungraded `へや` remains editable after activation. Settled larger-text landscape keeps subject/question/input/Submit separate and above Done/keyboard. | [11](EXTRA-008-11-final-light-axm-landscape-left.png) |

Screenshots are unmodified Simulator captures. Landscape files retain the Simulator's image orientation. Animation frames are not presented as settled outcomes. Temporary host-menu/Computer Use errors after the recorded interactions do not establish an app failure. A later Escape action dismissed the software keyboard; that later capture is not counted as keyboard-visible acceptance.

Manual accessibility observations: controls and labels were visually inspected at Default and Accessibility Medium; Done/Return, touch scrolling and native focus were exercised. Computer Use returned an empty application accessibility tree. Simulator's inspected Features menu had no VoiceOver action. Spoken VoiceOver, complete semantic navigation and contrast auditing remain unverified; these observations are not a VoiceOver pass.

## Focused automated evidence

The existing `test_extraStudyFixture_completesReadOnlyMeaningAndReadingPractice()` ran unchanged against this product. Explicit command-line selection overrode the local scheme's normal Lesson selection. Result `focused-extra-study.xcresult`: **1 passed, 0 failed, 0 skipped**, exit0,138.788s test duration, finished23:18:29UTC. The result tree confirms this exact test executed. Full quiet output, summary and test tree were read.

Its scope includes larger-text study geometry through rotations, meaning/reading practice, pronunciation controls, completion/relaunch and selected automated accessibility audits for hit regions, descriptions, clipped text and traits. It is not a manual walkthrough, VoiceOver test, contrast audit or full suite. The failing-before evidence for the exact Default portrait bug is the manual reproduction and structural trace, not a pre-fix execution of this test.

Command: `xcodebuild test`, project `apps/ios/WaniKani.xcodeproj`, local-only scheme `WaniKani-LocalKeyboardAudit`, configuration `StrictFixtureAudit`, owned Simulator destination, `-only-testing:WaniKaniUITests/WaniKaniUITests/test_extraStudyFixture_completesReadOnlyMeaningAndReadingPractice`, `CODE_SIGNING_ALLOWED=NO`. Isolated DerivedData and result paths remain local. No project, scheme, CI or validator changes belong to this repair. Hosted workflows remain disabled, not passing.

Independent source/trace review found no material standards issue and confirmed the lost-command diagnosis. It explicitly required final manual transition, completion and mode-return checks; those are logged above. A separate final evidence pass read this packet and the new requirement entries, inspected all eleven screenshots, and found no material claim, privacy or visual blocker. It supports this repair only, not full feature acceptance.

## Remaining limits

EXTRA-007/008/009/011/012/015/016/018 remain **partial** as whole requirements. Their other fixture states, full device/appearance combinations, error/retry paths and assistive checks are not all audited here. EXTRA-022 through EXTRA-025 are **missing**, with exact live-quiz observation unverified. No exclusion was approved or inferred. No requirement is declared fully verified by this scoped PR.

No live account mutation or credential exposure occurred. Fixture practice changed only isolated local progress. Old worktrees/devices were preserved. Full parity and the final clean-build/full-suite gate remain open.
