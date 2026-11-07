# Unused badge API removal

`NotificationManager.updateBadgeCount` created a `UNMutableNotificationContent`, assigned its badge and discarded it. Repository search found only the declaration, with no caller. The method has been removed so it cannot imply that it updates the app icon.

This bounded cleanup leaves scheduling, permission handling and pending cancellation unchanged. Review reminders still attach their existing badge payload. Delivered notifications and icon clearing require the separate reminder lifecycle work; the reported phone symptom was not reproduced here.

## Verification

Base `5d09a53`, app candidate `589b187`, November 7, 2026. All accounts and storage were synthetic and external transport was denied.

- Guarded Core runs 01 and 02 passed the same 11 XCTest tests before and after removal. The OS network-denial probe and positive-execution checks passed. There were no Swift Testing methods in this selection.
- The controlled lifecycle schedules 42 reviews, replaces that request with 5, then cancels pending work at 0. It checks real `NotificationManager` requests through the injected center. The fake center now tracks add/replace/remove consistently with its pending-request getter.
- Native component run 03 passed both existing dashboard scheduler tests, for authorized replacement and denied-permission cancellation. Wrapper exit 0, exact minima 2 unit / 0 UI, transport/result/runtime-warning checks passed.
- Standard fixture UI run 04 passed `test_settingsNotifications_persistAndExplainDeniedPermission` in 33.377 seconds. Wrapper exit 0, minima 0 unit / 1 UI. It checks preference relaunch and denied-permission presentation, not actual OS delivery.
- Added-line SwiftLint and adaptive foreground checks passed across both changed Swift files. Independent actual-diff review found no actionable issue.

A failing-before runtime regression was not practical for an unreachable method. The lifecycle baseline passed before removal; it is not presented as a reproduced stale-icon failure.

## Manual scope

On the owned iPhone 17 Simulator, a fresh denied-transport account opened Settings → Notifications. The synthetic reminder preference changed 0 → 1, remained 1 after Back/reopening, then returned to 0. Permission remained the fixture's Allowed state. Device control was closed. There is no changed UI in this cleanup, so no new appearance matrix is claimed.

No live account, website handoff, real notification prompt, actual delivery, delivered badge reset or phone installation was exercised. External package consumers were not verified. Account-scoped scheduling, truthful status, cancellation and configurable reminders remain separate acceptance work.

The subsequent [account reminder lifecycle](../account-study-reminders/README.md) replaces production scheduling with an account-owned coordinator and a testable supported badge-reset boundary. Its verification and OS limitations are recorded separately.
