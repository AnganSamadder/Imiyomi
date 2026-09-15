# Extra Study kana assistance

Extra Study now exposes native Kana Chart assistance during ungraded Reading questions. Manual fixture interaction confirmed insertion, Backspace, Done, swipe dismissal, background interruption, route re-entry and draft restoration after relaunch. This packet supports EXTRA-022, EXTRA-023, EXTRA-024 and EXTRA-025. It does not establish full Extra Study or accessibility parity.

## Source and isolation

Base `c7114a14d9814e5db072ddb41f91259c01a5b4c6`; product `9dc0bca2103be0f0190326349e0e1cb13c6913e1`. The built and installed debug dylib SHA-256 was `d93631d3a90e3858b420a94896e5eda411a366ccec61e0bee28d44ad3bfa3aa7`. No production code changed during the final manual walkthrough. A later UI-test observation correction requires full visibility before a kana tap; it does not change the app.

The sole device was the owned iPhone 17 Simulator, iOS 26.0.1, build 23A8464. Content, answers and storage were synthetic. Actual process arguments and only the three allowlisted environment fields were checked before interaction. PID31057 was preserved through the Mac lock and admitted again at resumption. It used:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario activeMidLevel -UITestingInitialSettings
-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-kana-final-20260915
```

PID74727 relaunched that namespace with `UICTContentSizeCategoryAccessibilityM`. PID75656 restored Default text. Both actual argument lists and all three environment guards were checked before interaction. Theme stayed System; only the owned Simulator appearance changed. Neither relaunch reset storage. The freshly resolved namespace violation marker was absent after the final manual session at about 14:00 UTC. That limited check is not exhaustive network proof. No real token, private endpoint, live study session or owner-account mutation was used.

## Official website comparison

Helium Computer Use observed the public [Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) and [Typing in Japanese guide](https://knowledge.wanikani.com/getting-started/japanese/wanikani/typing-in-japanese/) before implementation at 09:48 to 09:50 UTC on September 15, 2026. The final sequential comparison revisited both rendered pages at 14:01 to 14:02 UTC after the committed-app walkthrough.

The typing guide's animated example presents a purple vocabulary subject, a Reading label, an answer bar, a kana control and an inline chart. The observed open-chart frame has row/group tabs, kana tiles with smaller roman spellings, and Backspace. The accompanying text explains selection into the answer and using the spelling hints for keyboard entry. The Extra Study guide names Recent Lessons, Recent Mistakes and Burned Items, describes a shared quiz interface and optional practice, and explains retained unfinished progress and queue rollover.

The native adaptation keeps the purple subject emphasis, Reading context, current draft, kana selection, hints and Backspace. It replaces the inline row tabs with a dismissible iOS sheet, grouped scrolling grid and fixed bottom Backspace. At Default text the portrait grid has four columns; at Accessibility Medium it has two. Done returns to the answer without grading. Grading remains a separate Submit action. This is a semantic comparison, not pixel equivalence.

The exact current live Extra Study chart was not opened. Its applicability is inferred from the official shared-interface description and the typing guide's Lesson Quiz/Review example. No live mutation-dependent behavior is claimed as live-verified. No login was needed. Helium's Restore pages popover occluded the upper-right region, which was not credited. The available native-app screenshot API displayed inline captures without a file-save API; URL, time and visible structure are recorded here instead of a website PNG. Search or source inspection is not counted as Computer Use observation.

## Manual Simulator log

All times below are September 15, 2026, UTC. Final rows use product `9dc0bca2`, the owned device and synthetic namespace above. Screenshots are unmodified Simulator captures, not XCTest attachments. A capture supplements the listed actions; it is not proof of steps that were not performed.

| IDs / time / state | Exact actions and expected behavior | Observed result / evidence |
| --- | --- | --- |
| EXTRA-022 / 09:52 to 09:55 / baseline Light, Default | On accepted base `c7114a14`, Settings > Extra Study > Recent Mistakes. Type `room` with software keys, Submit, Continue. Expect Reading assistance. | Reading/input/Submit/keyboard are present but no chart entry. [01](EXTRA-022-01-baseline-light-default-reading-no-chart.png) records the missing behavior, not final acceptance. |
| EXTRA-022 / 13:49 to 13:50 / final Light, Default | Resume preserved Settings; tap Extra Study, wait through loading, select Recent Mistakes. Type `room` with software keys, Submit, then Continue. Tap the Reading toolbar's Kana Chart. | Meaning has no chart. Reading exposes it. The sheet settles with Current answer, Basic grid, kana and hints, Done, and disabled empty Backspace. [03](EXTRA-022-03-final-light-default-empty-chart.png). No chart action graded the question. |
| EXTRA-023, EXTRA-024, EXTRA-025 / 13:51 to 13:52 / Light, Default | Swipe the device grid from 200,710 to 200,390. Tap visible へ/he at device58,452 and や/ya at344,530. Swipe back to top. Tap Backspace at200,800, then Done at353,99. | Current answer becomes `へや`; Backspace leaves `へ`. Done closes the sheet and restores the Reading field, software keyboard and visible Submit without feedback. [04](EXTRA-024-04-final-light-default-done-refocus.png). Hints match the selected characters. |
| EXTRA-022, EXTRA-023 / 13:52 / Light, Default | Reopen chart. Swipe from device200,87 to200,680 to dismiss interactively. Reopen again, then press Simulator Home while the sheet is open. Tap the fixture app icon to return. | Swipe dismissal restores the same ungraded draft and keyboard. Home/return removes the stale sheet, retains `へ` and progress 1 of 2, and does not force the keyboard on foreground return. No screenshot-only interaction claim. |
| EXTRA-022, EXTRA-023 / 13:53 to 13:55 / Dark, Accessibility Medium | Back to Settings and reopen Extra Study. Then relaunch the same partition at larger text, verify admission, scroll Settings to Extra Study and enter it. Open chart. | Route re-entry and process relaunch restore Reading and `へ`, not an old chart presentation. Submit is visible above the keyboard. The chart uses a readable two-column grid; Done and Backspace remain available. [05](EXTRA-025-05-final-dark-axm-restored-chart.png). |
| EXTRA-025 / 13:55 to 13:56 / Light, Accessibility Medium, Landscape Left | Change owned-device appearance to Light while chart is open. Select Device > Orientation > Landscape Left. Use mapped device swipe100,600 to300,600. | Grid changes to five columns and scrolls; kana/spelling rows remain readable between navigation and fixed Backspace. [06](EXTRA-025-06-final-light-axm-landscape-scroll.png). Initial partially clipped rows were brought into view by scrolling. Two subsequent host taps lacked intermediate draft observations and are not credited as a landscape edit test. |
| EXTRA-022, EXTRA-023 / 13:57 to 13:59 / Dark, Default | Return Portrait. Relaunch same partition at Default text; verify admission and reopen Extra Study. Open chart, scroll to や, tap device344,399, then scroll to top. Done. Show software keyboard through Simulator I/O and Submit the retained `へや`. | Reading restores `へ`; chart appends や. [07](EXTRA-023-07-final-dark-default-draft.png). Done retains `へや`. Explicit Submit produces Correct and removes chart access. [08](EXTRA-023-08-final-dark-default-correct.png). Finish shows one subject/two questions completed and unchanged SRS. |

Computer Use mouse-wheel scrolling and drag did not move the native grid. Direct Simulator touch swipes did and were visually checked. An early pair of host taps returned an accessibility error without a changed draft; the successful device taps are distinguished above. During a later host menu correction, Escape also dismissed the sheet and hid the software keyboard. That is not an app regression or an automatic keyboard-restoration pass; the final run explicitly used Simulator's Toggle Software Keyboard. No host power/password setting changed.

Seven captures cover baseline absence and six distinct final states. The earlier Settings-only capture remains local; it adds no chart acceptance. The Mac was locked between the morning implementation and this final walkthrough; no lock bypass or device reset was used.

## Focused automated evidence

Three new Swift Testing contracts cover chart edits through existing draft persistence without grading, restoration without an old owner, rejection of stale owners after dismissal/retry, and write-failure recovery without reviving the failed owner. They use injected in-memory repositories/stores. The focused XCTest journey covers Meaning without a chart, Reading chart edits/Backspace/Done, relaunch restoration and final Correct feedback.

| Run | Exact result | Finish UTC / test duration |
| --- | --- | --- |
| `extra-kana-before` | Base app, exit65; 1 failed, 0 passed/skipped. Missing chart wait after correct Meaning and Continue. | 09:59:36.478 / 28.461501002311707 seconds |
| `extra-kana-unit` | Initial implementation failed to type-check the large view body. Exit65; zero tests executed. | Compile failure, no test duration |
| `extra-kana-unit-split` | Same behavior split into opaque computed view sections. Exit0; 3 passed, 0 failed/skipped. | 10:04:25.319 |
| `extra-kana-ui-final` | Missing generated local scheme. Exit65; zero tests executed. | 14:00:26.840 |
| `extra-kana-ui-manifest` | Compatible saved test-run manifest, exit65; 1 failed, 0 passed/skipped. Draft was `や`, not `へや`. Activity tree shows no scroll before へ and an explicit scroll before や. | 14:03:26.691 / 39.43907701969147 seconds |
| `extra-kana-ui-visible` | Exit0; 1 passed, 0 failed/skipped. All answer assertions retained, with an added intermediate `へ` assertion and full-visibility tap precondition. | 14:09:24.841 / 140.76846504211426 seconds |

The test-only correction follows the existing Review test's visibility rule: the complete kana button must lie between the chart navigation bar and Backspace before tapping. The corrected journey passed without changing production behavior. The product dylib hash remained identical. The generated local audit scheme was restored only in the ignored Xcode project to compile the changed UI test, using the existing app/core/UI target graph. No new target or committed test infrastructure was added.

All completed quiet logs and result summaries/trees were read. The failed manifest run's actual process had all three environment guards at 14:02:06.959, namespace `extra-kana-test-6B24C61C-C432-4017-AF70-009A529E5F7C`; its full actual argv was not captured. The final corrected run's actual process had explicit fixture/authenticated/activeMidLevel arguments and all three guards at 14:08:49.479, namespace `extra-kana-test-0F607D18-ADA8-4ED9-BA09-E400A7BC0B37`. That snapshot covers the observed process, not both launches independently. Earlier baseline/unit process monitors missed their hosts, so those actual-host checks are not claimed. Manual process admission is separate and did include argv. Raw logs and xcresults remain ignored in `.local/project-ops/extra-study-kana`. No full suite, clean build or new root-isolation pass is claimed.

## Remaining gates and review

The initial independent source review found no blocking defect in ownership or persistence handling. The final reviewer inspected the test-only correction, packet and all seven images, confirmed byte equality with the raw files and found no visible private data. The review requested the replay wording correction below. The empty Backspace state is faint in capture03; no all-control contrast acceptance is claimed. Whole requirements are not promoted by this packet. Exact live Extra Study chart behavior, spoken VoiceOver, numeric contrast, older iOS/other devices and opposite-landscape coverage remain unverified. App accessibility children were unavailable through the manual tools; static labels/hints are not spoken VoiceOver evidence. The persistence-failure/retry ownership path has focused unit evidence but was not manually fault-injected in this journey.

Recent Mistakes completion offers `Redo Lessons`, an intentional read-only lesson replay action in the source. This walkthrough did not open it, so replay remains a completion/navigation follow-up rather than a confirmed label defect. This slice does not certify all queue, error, completion or study behavior.

| Requirement | Native behavior | Manual / appearance evidence | Remaining acceptance gates |
| --- | --- | --- | --- |
| EXTRA-022 | Reading-only chart access and owned dismissal implemented | Open/Done/swipe/Home/route/relaunch exercised; Light/Dark and Default/Accessibility Medium sampled | Exact live chart reference, spoken VoiceOver, manually fault-injected persistence recovery; whole verdict not promoted |
| EXTRA-023 | Kana append and existing draft persistence implemented | `へや`, no implicit grading, restored `へ`, final explicit Correct; focused unit/UI passes | Exact live reference, manually fault-injected edit failure, spoken VoiceOver; whole verdict not promoted |
| EXTRA-024 | Single-character Backspace and empty disabling implemented | Empty disabled state, `へや` to `へ`, Done/refocus; focused unit/UI passes | Disabled-control contrast and spoken VoiceOver; whole verdict not promoted |
| EXTRA-025 | Shared kana/spelling hints implemented | Selected he/ya hints, adaptive portrait columns and larger-text landscape scrolling | Exact live reference, complete hint/control-family accessibility audit; whole verdict not promoted |

## Technical Analysis

ExtraStudyViewModel owns an ephemeral UUID for each chart presentation. Dismissal, session transitions, restoration, end confirmation and persistence failure revoke ownership. Insert/Backspace require the matching owner and eligible ungraded Reading state. They use the existing draft save path and do not submit or advance the queue. Roman prefixes use the existing converter before kana append.

ExtraStudyView separately tracks presentation and dismissal ownership. Route/scene checks reject late callbacks and prevent focus requests after forced dismissal or leaving the route. Normal Done/swipe dismissal requests focus only while the matching owner remains valid. The shared ReviewKanaChartView is unchanged. No persisted schema, AppContainer, root navigation, production transport or credential dependency changed.
