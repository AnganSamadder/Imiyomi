# Configurable study reminders

Settings → Notifications now separates saved choices from edits. Apply saves the lesson time, review-alert preference, quiet hours and optional minimum count together. A failed save keeps the prior verified choices active and exposes Retry/Revert. The master reminder switch still represents consent separately from iOS permission.

## Timing contract

Defaults preserve the earlier behavior: next positive future review bucket, lessons tomorrow at 09:00, quiet hours off, no minimum. Review alerts use the first future hourly forecast bucket that meets the saved count. The count is a lower bound observed at the last refresh, not a live due count. Quiet hours defer either alert until their end. Overnight windows are supported. There is at most one pending request per kind; a later verified refresh can plan another review alert. No repeating request or periodic background fetch is added.

A future lesson date survives foreground refresh under the same account, choices and calendar. A fresh zero lesson count, observed choices/calendar/access change, confirmed study or disable retires it. The anchor is held in memory: relaunch preserves choices, removes unverified requests and replans after successful bootstrap and a fresh Today observation. It does not promise the same pending date across relaunch.

Times follow the local calendar at reconciliation. A missing DST time moves to the next valid time. Lesson times and quiet starts use the first repeated time; quiet ends use the last. The iOS trigger carries the already-planned absolute instant in Gregorian UTC components to preserve that distinction. Foreground revalidation handles calendar/time-zone changes; exact background adjustment and delivery are not promised.

## Preference compatibility

Version 1 reads with conservative reminder defaults and is not rewritten on load. The first successful whole-settings save upgrades to version 2 while preserving other preferences. Version 2 requires valid reminder choices. Unsupported future headers fail before decoding unknown fields; ordinary saves retain the exact bytes and refuse to overwrite them. Failed atomic replacement rolls back to the exact prior payload, including version 1. Notification-only changes preserve configuration.

Accepted main `e2d9699` is the known guarded rollback target: it refuses version 2 reads/writes rather than dropping the choices. Older builds without that write fence are unsupported downgrade targets. Same-version unknown fields keep the existing decoder behavior. The file lock coordinates cooperating writers in this process; cross-process coordination is not established.

## Automated verification

- Core run 18: 34 XCTest and 30 Swift Testing methods passed, with the OS network-denial probe and execution guard. Includes version-1 literal/opaque unknown-field handling, version-2 round-trip/validation, future-header refusal, actual file rollback, thresholds, quiet windows, DST gaps/overlaps, anchor retention/retirement, and held-await account/cancellation cases.
- Native backend run 16: 75 unit methods passed, minimum 75 unit / 0 UI, complete wrapper exit 0. This includes shared Settings save/cancellation neighbors, four new saved-configuration/failure/retry/revert/unsupported-format cases, forecast propagation and iOS trigger-date computation. This run predates the final held-authority guard and editor.
- Native choices run 19: 30 policy/coordinator methods and one UI test passed, minimum 30 unit / 1 UI, complete wrapper exit 0. The UI test changes review/quiet choices, fails Apply, proves saved choices unchanged, retries and relaunches to verify persistence. It predates only line wrapping and an explanatory sentence edit.
- Regressions were preserved before fixes: foreground postponement, zero lessons while permission was blocked, backward clock changing an accepted anchor, configuration/calendar change and reversion while blocked, repeated-hour trigger ambiguity, and authority changing during a held add. Ordinary task cancellation retains the accepted anchor.
- Two independent source reviews found no remaining actionable defect after the confirmed fixes.

- Strict fixture run 21 at `1a688ea` passed 11 positive methods (46 parameterized cases) and two negative methods, with no skips and both runtime/result guards passed. Its reminder capability saves a nondefault minimum of four and requires the later forecast bucket containing five reviews, then disables and revokes ownership.
- Native run 24 at `f9632da` passed one UI method in 19.169 seconds, minimum 0 unit / 1 UI, full wrapper exit 0. An unsupported-format fixture keeps the compatible-version recovery message and omits reminder controls after Retry. Real file byte preservation is covered by Core tests, not this fixture.
- Final added-line SwiftLint and adaptive foreground audit passed across 23 changed Swift files. Narrow source fixes after run 19 were line wrapping and an explanatory sentence; production reminder behavior is unchanged.

The commands were the guarded `scripts/test-token-verification.sh` filter for `PreferencesManagerTests|StudyReminderCoordinatorTests|StudyReminderPolicyTests`, focused `apps/ios/Scripts/test.sh` selections with the stated exact minima, and `apps/ios/Scripts/test-strict-fixture-audit.sh`. Result-bundle, denied-transport and runtime-warning checks remain enabled. Independent safety/integration source reviews found no remaining actionable defect after the confirmed fixes.

## Manual acceptance

Standard Debug source `f9632da`, owned iPhone 17 Simulator, November 7, 2026. Fresh synthetic account and isolated storage with external transport denied; local notification center and January 15, 2025 fixture clock. These displayed dates/counts are synthetic plans, not actual OS-delivery evidence.

- Enabled reminders, opened Today and returned: review plan at noon with 15 reviews, lesson plan tomorrow at 09:00 with three lessons.
- Changed the native time picker to 12:08 AM. Saved choices and scheduled date stayed unchanged before Apply.
- Enabled a minimum, entered zero and used Done/Apply: inline validation rejected it. Corrected to six, enabled 22:00–07:00 quiet hours and applied. Saved choices showed 12:08 AM / minimum six / quiet hours; the lesson plan moved to 07:00, after the quiet window.
- Turned review alerts off without Apply, used Back and reopened: the saved on value returned, with the original saved plan intact.
- Inspected Light/Large and Dark/Accessibility Medium. Saved/status text wrapped; lesson, count, quiet-time controls and Apply remained reachable by scrolling. Apply was exercised at the larger size. Restored Light/Large, explicitly disabled reminders and closed device control.

The low-contrast navigation title after a live OS dark-mode change remains the previously recorded appearance limitation; the new editor content was legible. This is not complete dark-navigation, largest-text, VoiceOver or orientation acceptance. See the [earlier reminder receipt](../account-study-reminders/README.md) for that observation and OS API limitations.

| Saved choices and quiet-hour deferral | Invalid minimum recovery | Dark / Accessibility Medium, scrolled editor |
| --- | --- | --- |
| ![Synthetic saved choices and lesson reminder deferred to 7 AM](light-saved-quiet.png) | ![Zero minimum rejected without saving](light-invalid-count.png) | ![Quiet-hour controls and Apply wrap and remain reachable](dark-quiet-apply.png) |

No broad-suite pass is claimed. Existing unrelated failures remain preserved in [known broad failures](../test-foundation/known-broad-failures.md). Actual notification delivery, Focus/background behavior, physical badge clearing and phone installation were not exercised here. The SDK trigger-date assertion proves date computation, not notification delivery.
