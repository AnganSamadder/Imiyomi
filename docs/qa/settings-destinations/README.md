# Settings destinations

S03A moves the existing controls into Study, Audio, Notifications, and Data and Account. Appearance, Help, Community, and the Subjects/Search/Extra Study shortcuts remain reachable. Every destination shares the retained Settings model and recovery state. Preference keys, defaults and production device-local storage remain unchanged.

The website email section now explains the app's limits and offers the existing confirmed official-site handoff. It does not display example choices as if they were current settings. The [official app-settings guide](https://knowledge.wanikani.com/wanikani/app-settings/) was read and rendered during implementation. No authenticated website account was used.

## Candidate and automated checks

App and test source: `fa17a98fa644987d0a38cbab4952986f2bf7b31d`, based on accepted main `85ffa22969c9728c7551061058c19b2dfa19ce8c`. This documentation adds no app changes.

All native runs used the owned iPhone 17 Simulator, iOS 26.0.1, synthetic fixture accounts, isolated namespaces, denied external transport and reusable DerivedData. Focused runs used `apps/ios/Scripts/test.sh`, explicit selectors and exact unit/UI minima. Count, transport-marker and runtime-warning validation passed on the completed successful runs.

| Run | Candidate | Actual result |
| --- | --- | --- |
| Initial Audio navigation regression | Prior app | Failed at missing Audio destination |
| Root load-owner disposal regression | Prior owner | Failed three late-publication assertions, then passed after cancellation ownership was fixed |
| `s03-boundaries-01` | `71ffe68` | 2 unit + 4 UI passed, no failures or skips |
| `s03-integration-01` | `60486fa` | Failed: 35 passed, 4 failed, no skips, 39 total |
| `s03-repairs-01` | `fa17a98` | 1 unit + 4 UI passed, no failures or skips |

The failed integration run remains failed. It exposed a fixture reconstruction selector mismatch, an unreachable larger-text recovery test gesture, and a native confirmation popover that clipped the privacy message and omitted Cancel. The repair retains the fixture's admission selector, chooses scrolling from the observed control frame, and uses a native alert with the same confirmation actions and policy. The repair run passed all four formerly failing checks and the complete existing Extra Study practice/restoration journey, including its unchanged accessibility audit.

Across these runs, 26 distinct affected unit checks and 14 distinct UI journeys have successful evidence. They were not one green 40-test run. Unit coverage includes load cancellation, retained refresh failures, exact failed-save Retry/Revert, notification safe-off/cancellation, handoff policy, fixture durability, and held old-account save success/failure through actual account replacement. UI coverage includes light/dark/larger-text failed save, Back, durable Retry, cancelled initial loading, permission reentry, account replacement, existing study/audio/theme/notification persistence, sign-out confirmation, secure handoff and Extra Study.

Added-line SwiftLint and adaptive foreground checks passed across 11 changed Swift files. The inherited [broad-suite failures](../test-foundation/known-broad-failures.md) remain; no broad green result is claimed.

## Manual acceptance

Executed on the same candidate and owned Simulator:

- Light hub navigation and all destination rows remained available. Existing automated preference journeys passed. Additional manual Study changes set batch size 6, daily recommendation 16, correct-answer display off and Undo off; all four values survived cold relaunch without fixture reset.
- A retained snapshot with batch size 8 survived refresh failure. Retry held the load with controls disabled. Native Back cancelled it, restored the offline disclosure and Retry, and preserved the saved values without a stuck spinner.
- A failed Audio save remained visible after Back. At Accessibility XXXL in dark mode, Appearance kept its own content usable beneath a separately scrollable recovery panel. Retry and Revert were reachable; Retry saved the retained Audio draft and removed the error.
- Denied notification permission kept reminders disabled. Confirmation Cancel preserved the page. Continue recorded the synthetic recovery locally without opening iOS Settings.
- Official-site confirmation showed the full privacy message and Cancel. A deliberately discarded opener produced the failure alert; Retry, Cancel and reopening confirmation worked without leaving the app.

| Before, light | After, light |
| --- | --- |
| ![Previous long Settings page](before-light.png) | ![Compact Settings hub](after-light.png) |

| Dark, Accessibility XXXL | Recovery actions in Appearance | Official-site confirmation |
| --- | --- | --- |
| ![Larger-text hub](after-dark-larger.png) | ![Scrollable recovery actions](appearance-recovery-larger.png) | ![Privacy message and Cancel](official-site-confirmation.png) |

At Accessibility XXXL, labels can wrap heavily, including Retry/Revert. Natural scrolling keeps them reachable; these captures do not establish broad accessibility or VoiceOver focus acceptance. Actual iOS permission changes, notification delivery and phone behavior were not tested. No live account writes or phone installation occurred.

S03B separately handles Sign Out emphasis and confirmation on sync-error/cached screens. S03A does not close that remaining requirement.
