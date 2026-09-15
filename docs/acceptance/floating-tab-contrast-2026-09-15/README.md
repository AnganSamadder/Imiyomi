# Today floating-tab contrast

Today's scrolling content no longer shows through the floating tab labels in the sampled iOS 26 states. The final repair preserves dark tab material after a Review keyboard and device-theme transition. The earlier hard-bottom scroll effect failed that check and was replaced.

This packet covers narrow subgates of TODAY-014, TODAY-015, TODAY-016, TODAY-017 and SETTINGS-001, plus REVIEW-026 and LESSON-014 neighbors. Whole requirements remain partial. It does not establish complete Dashboard, theme, study or accessibility parity.

## Source and isolation

Base `16b3eec64b33052c6d9b7b7e4f11499781655373`; final product `2311a64710c83f7a348a51e7518ab289917cceea`. Built and installed dylib SHA-256 `39a403912bbe066495d6610733822d30e46c8212660d38177b68c4c1f763d556`. The final-source build-for-testing confirmation exited 0. Committing that unchanged source did not require another compilation. Final automation and manual interaction used this same product.

The sole device was the owned iPhone 17 Simulator, iOS 26.0.1, build 23A8464. All content and submissions were synthetic. Actual process arguments and only the three allowlisted environment fields were checked before manual interaction. Final PID21417 used:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario activeMidLevel -UITestDashboardRecovery
-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-floating-tab-mask-final-20260915
```

PID22451 relaunched the same namespace at `UICTContentSizeCategoryAccessibilityM`, omitting the process-local recovery flag. Neither launch forced app appearance or reset stored data. Theme remained System. The freshly resolved namespace violation marker was absent at 09:42 UTC. That is a limited check, not exhaustive network proof. No real token, private endpoint or live owner-account mutation was used.

## Official reference through Helium

Computer Use opened the public [How to Customize the Dashboard guide](https://knowledge.wanikani.com/widgets/how-to-customize-dashboard/) at 09:00 to 09:01 UTC on September 15, 2026. The rendered title and introduction lead into an embedded dashboard/profile-menu example and a Layout example. The latter separates Today's Lessons, Reviews and the forecast into cards, with Start Lessons, Advanced and Start Reviews controls. The profile menu uses an opaque dark panel. A final sequential comparison revisited those rendered examples at 09:42 UTC after the committed Simulator walkthrough.

The native app uses persistent iOS tabs and a stacked dashboard at larger text. The website example has no iOS floating-tab counterpart. The intended adaptation preserves the distinction between navigation and card content; it does not claim pixel equivalence, complete widget hierarchy or a live dashboard comparison. The repair changes the background beneath the tabs, not lesson/review actions, counts or widget ordering. The guide does not prove native offline/loading states.

No login was needed. No live settings or lesson/review controls were used. Helium's Restore pages popover occluded the upper-right region, which was not credited. The available native-app screenshot API displayed inline captures without a file-save API; the URL, time and visible structure are retained here instead of a website PNG. Web search is not counted as rendered-site observation.

## Manual interaction log

All times are September 15, 2026, UTC. Images are unmodified Simulator captures, not XCTest attachments. Coordinates below are host-window taps unless a device swipe is specified. Each final row uses product `2311a647`, the device and synthetic account above. Screenshots supplement the actual actions recorded here.

| IDs / time | Steps and expected behavior | Observed result / evidence |
| --- | --- | --- |
| TODAY-017, SETTINGS-001 / baseline | Compare System/Dark/Accessibility Medium Today with Refresh entering the tab area. | The prior committed app shows Refresh text beneath tab labels in [baseline 09](../dark-navigation-contrast-2026-09-15/SETTINGS-001-09-committed-dark-axm-tab-contrast-gap.png). This is a failure, not final source. |
| TODAY-017, SETTINGS-001 / 09:23 to 09:26, rejected `11fec933` | With Today-only hard-bottom effect, enter Review, type `sample` on the software keyboard, switch device Light to Dark, submit locally and return Today. | Review tabs become dark, but Today has pale material and weak selected-label contrast. [11](TODAY-017-11-hard-bottom-scoped-theme-transition-gap.png), 09:26:28.371, preserves the rejected approach. |
| TODAY-015 / 09:36, final Dark/Default | Launch guarded recovery fixture. Expect offline error and reachable Retry. | Offline message and Retry visible, navigation distinct. [13](TODAY-015-13-final-dark-default-error.png), 09:36:20.187. Initial loading had already finished before inspection, so it is not credited. |
| TODAY-014 / 09:36, final Dark/Default | Tap Retry at 190,527. Expect loading, then populated summary. | Loading summary appears, then 3 lessons and 12 reviews. [14](TODAY-014-14-final-dark-default-loading.png), 09:36:32.393. |
| TODAY-016 / 09:36, final Dark/Default | Tap Refresh at 190,547. Expect progress without dropping loaded counts. | Refreshing dashboard and disabled Refreshing button appear with counts retained, then complete. [15](TODAY-016-15-final-dark-default-refreshing.png), 09:36:47.203. |
| TODAY-017 / 09:37 to 09:39, final Dark/Default | Repeated portrait device swipes 250,700 to 250,180 reach the last Community widget. Select Device > Orientation > Landscape Left. Scroll to final action and tap Book Clubs at 350,337. | All three final actions clear the cover. [16](TODAY-017-16-final-dark-default-landscape-last-action.png), 09:38:30.782. Book Clubs opens native Community with its local category context; Done at 675,123 returns Today. CUA wheel scrolling did not move the landscape page. The successful mapped device swipe was 100,600 to 330,600; only that gesture is credited. |
| TODAY-017, SETTINGS-001 / 09:39, final Light/Default | Select Portrait explicitly, change device to Light, inspect the final widget after Done. | Book Clubs and navigation remain visible above the bottom edge. [17](TODAY-017-17-final-light-default-last-action.png), 09:39:27.200. |
| TODAY-017 / 09:39, final Light/Accessibility Medium | Relaunch same namespace without fault flag, verify actual admission, inspect Today. | Today opens with 3 lessons and 12 reviews, no re-armed failure and no text bleed. [18](TODAY-017-18-final-light-axm-relaunched.png), 09:39:51.166. This does not prove scroll-offset restoration; Today returns to the top. |
| REVIEW-026, SETTINGS-001 / 09:40, final Accessibility Medium | Tap Reviews at 132,780. Enter `sample` with software keys. Switch device Light to Dark with keys visible, then Submit at 190,502. | Draft and Submit stay above the keyboard. Local Incorrect feedback shows `sample`, Correct: Speech, Undo and Next; tabs remain dark after dismissal. No live review was submitted. This is a neighbor check, not complete answer or keyboard parity. |
| LESSON-014 / 09:40, final Dark/Accessibility Medium | Tap Lessons at 187,780; tap Next Subject at 184,716. | Ground Study 1/3 advances to School Study 2/3. Previous/Next and tab labels remain visible. No live lesson started and no quiz completion claimed. |
| TODAY-017, SETTINGS-001 / 09:40 to 09:41, final Dark/Accessibility Medium | Return Today at 75,780. Swipe device 250,720 to 250,520, tap revealed Refresh at 190,610, then reverse swipe 250,420 to 250,720. | Dark tabs retain pink selection without Refresh text bleed. [19](TODAY-017-19-final-dark-axm-theme-transition.png), 09:40:53.542. Refresh is fully revealed and tappable; counts remain 3/12, and reverse scrolling returns to the top. No transient loading frame was observed in this non-delayed refresh. |

Eight new captures answer distinct questions: rejected transition, error, loading, retained refresh, last-action landscape, Light/Default, larger-text relaunch and final Dark transition. Earlier candidate captures remain in ignored local history. They are not represented as final acceptance.

## Focused automated evidence

The existing `test_todayRecovery_retriesInitialFailureAndRetainsContentWhileRefreshing` now selects explicit authenticated fixtures, deny-all transport and a fresh namespace. Two stale combined-label assertions now check the Reviews button's exact accessibility value, `12 available`; the count requirement was not removed. Loading, Retry, retained lesson/review counts, refresh completion and error checks remain.

| Run | Source / result | Test duration / finish UTC |
| --- | --- | --- |
| `today-recovery` | Earlier hard-bottom candidate; exit 65, 1 failed, 0 passed/skipped. Stale `12 reviews available` query failed after Retry. | 34.041563987731934 seconds / 09:05:33.780 |
| `today-recovery-corrected` | All-screen hard-bottom with corrected query; exit 0, 1 passed, 0 failed/skipped. Not final visual source. | 41.016867995262146 seconds / 09:08:16.204 |
| `today-only-recovery` | Rejected Today-only hard-bottom `11fec933`; exit 0, 1 passed, 0 failed/skipped. | 44.61716306209564 seconds / 09:22:56.538 |
| `today-mask-recovery` | Final `2311a647`; exit 0, 1 passed, 0 failed/skipped. | 42.276180028915405 seconds / 09:35:26.571 |

Full quiet logs and result summaries/trees were read. The final test reused the compatible built product through test-without-building, one owned destination, `WaniKani-LocalKeyboardAudit`, `StrictFixtureAudit`, parallel testing disabled and only the named test. It does not assert colors. The final-source build confirmation exited 0 with the existing target-order warning. No full suite, clean build or new lower-level test pass is claimed.

The final actual automated launch was captured at 09:34:51.582 with explicit fixture/recovery arguments and all three guards, namespace `today-recovery-580B5765-4F65-4475-B64B-938E562623C0`. The first failed run's actual process snapshot was missed after a monitor initially matched itself; that output was not app admission proof. Later corrected runs had actual admission checks. Raw logs/results remain ignored in `.local/project-ops/floating-tab-contrast`.

## Review, remaining gates and technical analysis

Independent source review found no blocking issue in the final delta and requested the last-control/rotation checks above. The reviewer then read this packet and all eight images, confirmed byte equality with the raw captures, found no visible private data and accepted the narrow evidence claims. The cover is excluded from hit testing and accessibility. It masks pixels, not underlying accessibility elements, and is not an accessibility-semantic fix. Spoken VoiceOver and a numeric contrast audit remain unverified. The CUA tree exposed Simulator chrome, not app accessibility contents. Existing weak secondary/control colors outside the tab overlap are not accepted by this packet.

Only the installed iOS 26.0.1 runtime was available. Unlike the rejected API-only change, the final Today cover also runs on older iOS versions. Older-iOS rendering, other device sizes, the opposite landscape direction and larger-text landscape were not exercised here. These are remaining verification limits, not approved exclusions. Complete website states, all widget actions and all requirement subgates remain outside this repair.

**Technical Analysis:** AppScreen already covers the top safe area with the effective screen background. Today now opts into the same treatment at the bottom, using the measured safe-area height. The final base diff adds no layout inset, padding, scroll request, lifecycle hook, transport or persistence change. Other callers retain their original top-only scroll effect. Hard-bottom effects removed text bleed but produced unacceptable theme-transition material; the final cover preserves automatic tab styling while preventing the sampled underlying-content overlap.
