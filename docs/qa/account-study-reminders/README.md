# Account-owned study reminders

Local study reminders now have one root-owned coordinator. Successful current bootstrap admits scheduling; account cleanup invalidates it before fallible storage cleanup. A producer carries its account and study revision so delayed Today data or a late notification add cannot replace another account's requests.

Saved reminder intent remains separate from iOS permission. Losing permission cancels study requests without saving the preference off. An explicit disable suppresses this account generation immediately, including when the preference save fails; Retry must commit the requested preference before scheduling can resume. Settings displays accepted request dates/counts, blocked/stale/empty states, partial failures and Retry.

The default remains the next positive future forecast bucket and lessons tomorrow at 09:00 in the current calendar. No immediate overdue catch-up is added. New reconciliation requires a Today observation younger than 24 hours, rechecked after scheduling awaits. Already accepted one-off requests can remain until their dates; this is not a 24-hour background expiration promise. Known subscription expiry bounds planned dates.

Foreground verification uses an account GET with existing account/reference authority checks. It does not invoke full sync, post pending reviews or traverse the catalog. Confirmed review finalization and lesson starts invalidate the old reminder input and request a fresh Today snapshot. An in-flight older read drains before that follow-up; typing, grading, Undo and uncertain submission paths do not trigger this hook.

New requests contain typed plan metadata and no positive app badge. Legacy/obsolete study requests and delivered study notifications are removed through owned identifiers, leaving unrelated identifiers alone. The supported badge API clears old badge counts. Scheduling/readback is evidence of acceptance, not delivery.

## Automated checks

App source `0805166`, based on accepted main `5348010`, November 7, 2026. Synthetic credentials/storage; denied transport. No live account writes.

- Guarded Core run 13: 11 XCTest plus 19 Swift Testing methods passed, including 15 coordinator and four root-admission methods. OS network-denial probe and positive-execution guard passed.
- Native run 11 at `ae93674`: 12 XCTest plus 69 Swift Testing methods (81 unit total) and one Notifications UI test passed. Exact minima 81 unit / 1 UI, wrapper exit 0, transport/result/runtime-warning checks passed. UI permission-loss/recovery journey: 32.196 seconds.
- Native run 16 at `0805166`: two XCTest plus 27 Swift Testing methods (29 unit total) passed. Includes coordinator cases, full parameterized lesson retirement suite, accepted review finalization with interval guard retained, uncertain review withholding the hook, and shared Settings disable/permission recovery. Minima 29 unit / 0 UI; wrapper exit 0, runtime/transport/result checks passed.
- Confirmed-study held-response regression failed before its fix: two reads instead of three, stale status and no requests. It passed afterward with a third read and the fresh count. Cleanup cancellation and input aging during held add also failed before their fixes and passed afterward.
- Added-line SwiftLint and adaptive foreground checks passed across 27 changed Swift files. Independent safety/integration diff reviews found concrete issues, now fixed and rechecked; the final source review found no new actionable issue.

A wider selection reproduced two already-recorded Extra Study failures (cross-kind blacklist guidance and rollover retention). Another existing accepted-review test still expects a cooldown deadline to disappear, contrary to the interval guard; its original assertion remains unchanged. These failed runs are preserved and are not broad-suite passes. See [test foundation](../test-foundation/README.md) and [known broad failures](../test-foundation/known-broad-failures.md).

- Strict fixture run 17 passed 11 positive methods (46 parameterized cases) and two negative methods, zero failures/skips. Both result/runtime guards passed. Its new capability probe enables the synthetic preference, adds and reads back a request, disables it and retires the account owner.

## Manual acceptance and limits

The owned iPhone 17 Simulator used the standard Debug artifact from run 16, with a fresh denied-transport synthetic account. Permission and notification transport were local fixture adapters. The fixture clock is January 15, 2025; dates shown below are synthetic plans, not real iOS requests or delivery evidence.

Settings → Notifications began off. Enabling showed the waiting-for-Today state. Opening Today and returning displayed a review plan with 15 reviews and a next-day 09:00 plan with three lessons. Changing synthetic permission to denied, then reopening Notifications, retained the enabled switch, removed planned rows and displayed the blocked state. Restoring permission restored both plans without another consent change. Explicit disable removed the rows and remained off after Back/reopening.

Light/Large and Dark/Accessibility Medium reminder content was inspected. The status, dates and counts wrapped and remained scrollable. Fixture controls obscured the largest accessibility size, so that size is not accepted. The navigation title remained low contrast after the live OS appearance change; this retains the earlier appearance observation and needs a matched baseline investigation. No complete dark-navigation or broad accessibility pass is claimed. Light/Large was restored and device control closed.

| Scheduled, Light | Blocked, Light | Scheduled content, Dark / Accessibility Medium |
| --- | --- | --- |
| ![Synthetic scheduled reminder plans](light-scheduled.png) | ![Saved intent retained while synthetic permission is blocked](light-blocked.png) | ![Reminder rows wrap at Accessibility Medium; navigation-title limitation remains](dark-accessibility-medium.png) |

Configurable timing, quiet hours, thresholds and preference-version migration are covered by the [subsequent configurable-reminders receipt](../configurable-study-reminders/README.md). Focus/background timing, actual OS delivery, physical badge clearing and phone installation were not exercised. The real `UNUserNotificationCenter` add/removal/badge calls still need platform acceptance; fake-center, request-construction and fixture-graph checks do not establish those OS effects.
