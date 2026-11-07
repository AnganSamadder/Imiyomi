# Progress source and coverage

Accepted base `343e3c9`, tested app `060c39e`, November 6, 2026. All execution uses synthetic accounts, isolated storage and denied external transport.

## Behavior

Level and SRS cards describe saved account state. Every review comparison card identifies reviews recorded on this device and possible earlier/other-device gaps. Days Studied and Activity Heat Map explain that saved assignment lesson-start dates may come from study elsewhere. The account-created date is separate; the earliest recorded activity does not establish a tracking start or continuous history.

Loaded cards remain marked as last-loaded data after refresh failure, during retry and after cancellation. Only a successful current-generation read clears that state. Existing counts, unknown accuracy denominators, checked retained-event reads and production official-streak unavailability remain unchanged. No local-streak or history-reconstruction feature is added.

Explicit accessibility containers preserve each card's child identifiers, including the refresh Retry action.

## Executed checks

`candidate-07` at `060c39e` passed 14 Swift Testing methods and two UI journeys, with zero failures or skips. `Scripts/test.sh` exited 0 with minima 14/2, result validation, denied-transport checks and runtime-warning rejection intact. The larger-text failed-refresh/Retry journey took 143.923 seconds; partial-history, unknown accuracy and heatmap selection took 31.752 seconds. The longer journey has a bounded 240-second allowance and controlled drags.

The unit selection contains `FixtureProgressRetainedActivityTests`, `ProgressRetainedActivityPresentationTests` and `ProgressRouteEntryTests`. It checks none/partial history, missing catalog/question details, midnight/restoration, invalid probe refusal, retained-data failure/recovery and cancelled held reads. The new regression retains nonzero snapshot A through failure, a held retry and cancellation, then replaces it with distinct B and clears stale status. Independent models begin without another model's data or stale state.

- Guarded Core selection `ProgressSnapshotTests|ProgressLocalActivityRepositoryTests|ProgressCommittedHistoryTests`: 7 XCTest tests and 11 Swift Testing methods passed, mandatory OS network-denial probe confirmed errno 1, wrapper exit 0. These cover saved SRS versus dated activity, committed-only history, account clearing, malformed rows and independent accuracy denominators. Core source is unchanged.
- Behavioral RED at `40d1e16`: the old fetch behavior with a default-false flag failed three stale assertions in one method, in 0.427 seconds. The initial old-app UI failure occurred before scrolling and is not before/after proof.
- Earlier UI attempts failed on offscreen queries and parent identifiers replacing child identifiers. The AX captures confirmed those collisions. Failed attempts are not wrapper passes; the final run reaches the actual Retry button and visible accuracy value.
- Added-line SwiftLint and adaptive-foreground checks passed. Independent source reviews found no actionable defect; the final additional error-card grouping follows the reviewed container fix.

## Manual and reference acceptance

At app source `42da069`, normal Light on the 402-point iPhone 17 Simulator shows the saved-state, review, Days Studied and heatmap notes. The partial unknown-current probe keeps two reviews, unknown accuracy and two recorded activity days. Both mixed-source notes name saved lesson-start dates, possible other-device origin and unknown gaps.

![Recorded days and mixed-source coverage](days-partial-light.png)
![Heatmap sources and recorded totals](heatmap-partial-light.png)

Dark Accessibility M shows readable wrapping for the account note, checked-read failure, Retry and recovered review card. Actual foreground reentry produced the failure; tapping Retry cleared the error/stale note and retained two reviews. The recovery probe's known shapes yield 67% current and 100% previous accuracy; these are fixture facts.

![Retained data after failed refresh](stale-error-dark-large.png)
![Recovered review card at larger text](review-recovered-dark-large.png)

A returning-account empty-history probe shows No retained activity and keeps official Study Streak unavailable.

![Empty retained history](empty-history-light.png)

The final app adds one accessibility container around the error card; its copy, layout and data behavior match these inspected screenshots. The final automated run verifies its Retry identity and action.

The rendered public [Heat Map guide](https://knowledge.wanikani.com/widgets/heat-map/) describes completed lessons and reviews and selectable periods. Native navigation and locking remain, with narrower saved/retained inputs labeled explicitly. The [Correct Percentage](https://knowledge.wanikani.com/widgets/correct-percentage/) and [Study Streak](https://knowledge.wanikani.com/widgets/study-streak/) guides describe website features; this change makes no complete-history or official-streak parity claim.

A held read across actual native account-root replacement remains unproved; separate-model assertions do not certify that lifecycle. No broad-suite, VoiceOver, orientation, physical-performance or phone-installation claim is made here.
