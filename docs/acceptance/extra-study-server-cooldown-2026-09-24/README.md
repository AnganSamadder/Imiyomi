# Extra Study server retry and cooldown guidance

EXTRA-014/011. Repeated synthetic server failures recovered without changing the saved decision. Manual cooldown testing then found stale guidance: Retry became enabled while the message still promised a 30-second wait. Commit `6f84b17e098f89dcd869511329c0e258d928a080` fixes the countdown and retry-ready message. Both saved-session and no-session error screens passed the sampled final manual checks. Whole-item parity remains incomplete.

## Source and setup

Baseline accepted source `1b84f1afda98c449a256097b266817db3e8ed1dc` contains product `e29b6ac9b40d7d3435de89aa803178615444317c`. Baseline debug-dylib SHA-256 was `fd5130a7351eaea684e63c9600989dd392437b2146f5191116b3078a65664424`. Captures 01 through 05 are baseline observations, including the stale-message failure. Captures 06 through 09 use committed repair `6f84b17e098f89dcd869511329c0e258d928a080`; built and installed debug-dylib hashes matched `e879522e7b2956c5950a1d4292a29a869033e6822a7153430e5d61dd11cc9c59`.

Owned iPhone 17 Simulator, iOS 26.0.1/build23A8464, `03AE9899-0254-48ED-A8CA-EB3A848AB955`. Retained namespace `canonical-extra-offline-manual-20260924`, Reading answer へや/Correct, 2 of 2 questions, 0 of 1 subjects, awaiting explicit Finish. No reset, raw storage edit or new local grading in this journey.

Before interaction, actual baseline processes 21247/21660 and final processes 24421/25049/25437 were checked for explicit UITesting, FixtureAccount, FixtureAccountAuthenticated, activeMidLevel and UITestingInitialSettings arguments, plus these guards. Process 25049 used the separate fresh namespace described below; all others used the retained namespace.

```text
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-extra-offline-manual-20260924
```

21247 used Light/Default with `-FixtureExtraStudyReadHold -FixtureManualLoadingControl -FixtureExtraStudyReadFailure serverError -FixtureExtraStudyReadFailureCount 2`. Processes 21660 and 24421 used Dark/Accessibility Medium with the same held-read controls and `-FixtureExtraStudyReadFailure rateLimited -FixtureExtraStudyReadFailureCount 1 -FixtureExtraStudyReadRetryAfter 30`.

25049 used Light/Default, the fresh namespace `canonical-extra-cold-cooldown-manual-20260924`, and the same rate-limit setup with a 20-second wait. It had no saved session. Final process 25437 returned to the retained namespace at Light/Default without any fault or held-read selectors. Both namespaces' network-policy violation markers were absent at 04:39:35 UTC. No live account mutation or credential exposure occurred.

## Manual log

Times September24,2026 UTC. All captures are raw manual Simulator screenshots.

| Time / IDs | Interaction | Observed result |
| --- | --- | --- |
| 04:20–04:21, EXTRA-014/011, Light/Default | Four Settings upward swipes and one short downward adjustment; tap Extra Study. | Held refresh restores saved Reading decision/progress at2of2 questions,0of1 subjects. Loading card describes saved-session retention. No completion or resubmission. |
| 04:21, EXTRA-014/011, Light/Default | Tap QA Release Fixture Loads. | Service unavailable/status503, retained-session message and Retry Queue Refresh appear [01](EXTRA-014-01-first-server-error-light-default.png),04:21:42. |
| 04:21, EXTRA-014/011, Light/Default | Tap Retry Queue Refresh. | Second503 appears with2failed attempts, same progress [02](EXTRA-014-02-second-server-error-light-default.png),04:21:56. No second QA release was needed. |
| 04:21–04:22, EXTRA-014/011, Light/Default | Tap Retry Queue Refresh again. | Error clears, current count returns,へや/Correct/Finish remain [03](EXTRA-014-03-server-recovered-decision-light-default.png),04:22:15. Subject is still0of1; Finish was not tapped. |
| 04:22 to 04:25, EXTRA-014/011, Dark/Accessibility Medium, baseline | Relaunch with cooldown selectors; verify actual guards. Seven Settings swipes. Pause when Computer Use reports Mac locked. After access returns, recheck the same process and enter Extra Study. | No bypass or reset. The preserved fixture remains intact and restores the saved decision during held loading. |
| 04:25, EXTRA-014/011, Dark/Accessibility Medium, baseline | Release the held read at 04:25:22. Tap disabled Retry during the 30-second interval. | Paused state remains unchanged [04](EXTRA-014-04-disabled-cooldown-early-tap-dark-axm.png),04:25:37. After the interval, Retry enables but the message still says another attempt will be allowed in 30 seconds [05](EXTRA-014-05-enabled-retry-stale-message-dark-axm.png),04:26:28. This is the reproduced defect. |
| 04:26, EXTRA-014/011, Dark/Accessibility Medium, baseline | Tap enabled Retry, then scroll to the answer. | Error clears; へや/Correct/Finish and 2 of 2 questions remain. No completion or resubmission. Observed inline without another baseline PNG. |
| 04:33 to 04:35, EXTRA-014/011, Dark/Accessibility Medium, committed repair | Install the committed build; verify hash/process guards. Seven Settings swipes, Extra Study. Release the held read at 04:34:47; tap disabled Retry. | Live text decreases: inline observations showed 27 and 12 seconds; durable capture [06](EXTRA-014-06-final-countdown-dark-axm.png),04:34:59, shows 18 seconds with disabled Retry. Early Retry leaves the state paused. After expiry, text changes to "You can retry now" with enabled Retry [07](EXTRA-014-07-final-retry-ready-dark-axm.png),04:35:46. A slow gesture call resolved before more input was sent. |
| 04:35 to 04:36, EXTRA-014/011, Dark/Accessibility Medium, committed repair | Tap enabled Retry, then scroll to the answer. | Error clears and saved へや/Correct/Finish remains. No automatic subject completion. |
| 04:36 to 04:38, EXTRA-014, Light/Default, committed repair/no saved session | Launch fresh namespace, verify guards, three Settings swipes, Extra Study. Release at 04:37:20; tap disabled Try Again. | No-session card counts down, observed at 15 then 3 seconds; early tap leaves it paused. After expiry, ready guidance and enabled Try Again appear [08](EXTRA-014-08-final-cold-retry-ready-light-default.png),04:38:01. Explicit retry recovers Practice Modes. No practice session started in this namespace. |
| 04:38 to 04:39, EXTRA-011, Light/Default, committed repair | Relaunch retained namespace without fault selectors, verify guards, four Settings swipes, Extra Study. | Saved へや/Correct/Finish, 2 of 2 questions and 0 of 1 subjects restore [09](EXTRA-011-09-final-relaunch-decision-light-default.png),04:39:35. Finish remains untapped. |

The blue QA release overlay obscures lower tab content; no tab-layout acceptance is claimed. It is test control, not production UI. Nine captures preserve five distinct baseline/error states and four final states across the two error-screen variants and relaunch. Countdown observations are sampled, not a timing-precision measurement.

## Rendered website comparison

The [public official Extra Study guide](https://knowledge.wanikani.com/widgets/extra-study/) was observed read-only in rendered Helium Incognito at 04:16 before this journey and again at approximately 04:39 after final manual validation. Its white prose section below the three-mode widget explains retained unfinished progress and category counts. No account is required. Native recovery preserves the unfinished subject and answer while adding explicit native retry guidance.

The guide does not depict the 503 or rate-limit card. Those live transients were intentionally not induced against the owner account. Recovery is implemented and fixture-verified, not live-verified. No website screenshot export was available through the documented Computer Use API; this URL/time/structure record is the durable reference.

## Focused automated evidence

Local results are under `.local/project-ops/extra-study-server-cooldown/`. Full quiet logs, result summaries and test trees were read. These are integration tests, not manual Simulator interaction or XCUITest.

- `cooldown-red-20260924.xcresult`: exit 65, 1 failed, 0 passed/skipped, finished 04:29:33.494 UTC. The strengthened `RootFactoryScenarioIsolationTests/extraStudyRateLimitFixtureWhenDeadlineExpiresRetriesThroughAdvancingClock()` fails because the expired message still promises a wait. The short-lived actual test host was missed by process sampling; no runtime guard-capture claim for this run.
- `cooldown-green-20260924.xcresult`: exit 0, 2 passed, 0 failed/skipped, finished 04:31:10.201 UTC. The deadline test and `extraStudyReadFailureScriptIsTypedCountedAndRepeatable()` passed. Actual host 24037 had explicit fixture arguments and guards 1/1 with run ID `native-unit-tests`; individual test stores use UUID namespaces. This proves model guidance/retry behavior, not the live TimelineView.
- `committed-build-20260924.log`: incremental committed-source build exited 0. Existing manual-target-order warning remains. No full clean build/full suite claim.

## Technical Analysis

The old message interpolated the original retry duration while only the button refreshed. The repair derives remaining seconds from the existing deadline and injected clock, rounding upward while time remains. After expiry it reports retry availability. Both failure cards now render message and button in the same existing one-second TimelineView. Request gating, repository calls, saved-session persistence and account isolation are unchanged.

Independent source/test and final report/image review found no blocker. All nine captures were inspected; the distinction between inline countdown observations and capture 06 was clarified. Runtime accessibility/VoiceOver, numerical contrast, rotation, broader appearance/device combinations, rate-limit persistence across process termination and exact official transient visuals remain unverified. The CUA app tree exposed only Simulator chrome. Whole EXTRA-014/011 remain partial; no exclusions or verdict promotions.
