# System-appearance startup status bar

Scope: SETTINGS-001 and COMMUNITY-033 appearance subgates. The committed repair makes the status bar readable when Community is presented at startup with native Theme set to System on a Dark device. It remains readable after dismissal and through the sampled native/device theme changes. **Floating tab-bar contrast is not resolved:** bright Today content still shows through the bar at larger text. Neither whole requirement is promoted.

## Source and isolation

Baseline: `46a620b9361e3722defae88fbe81a6a0f8a8ed29`, product dylib SHA-256 `18d6abd2ea440a222a2fe0a04c859c3fe51fc6a1775b98f3571a18656896fe47`. Final committed source: `607e3713cca056f65e0ddb0eaedb1bea122aa528`, installed dylib `497ca2e0d20b198f8a64c813ae95d24a0dd0ae74a5306b6dd6f867489d4a11fe`. A committed-source build-for-testing completed with exit 0 before final installation; no source changed during the final walkthrough.

Owned iPhone 17 Simulator, iOS 26.0.1 (23A8464), portrait. All data is synthetic. Each process's actual arguments and only the three allowlisted environment fields were checked before manual interaction. Final process 4144 used:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario communityLoaded
-FixtureCommunityNavigationSaveFailureOnce
-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-dark-chrome-final-20260915
```

Relaunched process 6118 kept the same namespace, omitted the failure flag and used `UICTContentSizeCategoryAccessibilityM`. Neither final launch forced `-darkModeEnabled` or reset stored navigation. Theme was returned to System before relaunch. Omitting the process-local failure flag tests saved navigation, not durable consumption of fault injection. The namespace's violation marker was absent in the freshly resolved app data container at 08:52 UTC; absence is a limited check, not exhaustive network proof. No live owner-account mutation, real token or private endpoint was used.

## Rendered official reference through Helium

The public [App Settings guide](https://knowledge.wanikani.com/wanikani/app-settings/) was observed through native Computer Use at 08:16–08:18 UTC on September 15, 2026. Its blue guide header precedes the settings explanation. Scrolling reveals an embedded official settings image: App/Account/API Tokens/Danger Zone tabs, Lesson Settings on the left, Review Settings on the right, labeled dropdowns and a Save action. The image shows batch size 5, recommended daily lessons 15, interleaving, SRS indicator and review ordering. Those are reference content, not native implementation claims.

Final sequential comparison at 08:51 UTC revisited that rendered image after the committed Simulator walkthrough. The guide does not depict the native System/Light/Dark picker. That picker is an explicitly local iOS adaptation; it must not change website preferences. The repair changes OS navigation/status presentation, not the guide's preference semantics. No live account-settings destination or Save control was used.

The public [Welcome topic](https://community.wanikani.com/t/welcome-to-the-wanikani-community-please-read-this-first-%E2%9C%A8/8) was revisited at 08:51 UTC in Helium. The current viewport retained topic identity above the Related topics table, with topic/category labels, Replies, Views and Activity columns and a blue Reply action. This corroborates the separate topic/content hierarchy, not a native status-bar color or local storage-error state. Earlier rendered parent/child/Back observations remain in the [Community navigation packet](../community-navigation-2026-09-15/README.md#website-comparison-through-helium).

The native topic uses a sheet with Back/Done, a larger title card and stacked content. The sampled status-bar repair preserves those controls and topic identity. It does not establish complete metadata, responsive, reply or topic-detail parity. Website mutation-dependent states were intentionally not exercised. Helium's Restore pages popover occluded the upper-right region; no observations are credited there. The available native-app screenshot API displayed inline images but provided no file-save API; detailed URL/time/viewport observations are retained instead of a website PNG. No substitute web search is credited as Computer Use.

## Manual interaction and comparisons

All times below are September 15, 2026, UTC. Capture timestamps are original PNG modification times. These are manual taps/swipes with Computer Use/Simulator controls, not XCTest attachments. Screenshots alone are not interaction evidence.

| IDs / time | Steps and expected behavior | Actual result / capture |
| --- | --- | --- |
| SETTINGS-001, COMMUNITY-033 / 08:10–08:12, baseline | Fresh `activeMidLevel` partition, System/Dark/Default. Visit Today and Settings; choose Light, Dark, System; scroll Settings to Community and open it. Switch device Light then Dark while presented. | Readable status bar in these manually presented states. [01](SETTINGS-001-01-dark-default-community-manually-presented.png), 08:12:38.773, records the working manual-entry comparison. |
| COMMUNITY-033 / 08:12–08:14, baseline | Fresh `communityLoaded` partition with System/Dark/Default; inspect startup Community, tap Done at host (311,183), inspect Today. | Black status content is unreadable against Dark both before and after dismissal: [02](COMMUNITY-033-02-dark-default-startup-status-unreadable.png), 08:13:04.350; [03](COMMUNITY-033-03-dark-default-dismissed-root-chrome.png), 08:13:34.338. Baseline selected Today is pink and inactive labels white; do not misattribute a later candidate's white-selection regression to this baseline. Relaunch with explicit Dark made status readable, narrowing the failing condition but not proving an OS internal cause. |
| COMMUNITY-033 / 08:19–08:20, rejected candidate | Defer initial presentation to a one-time appearance task; launch fresh System/Dark/Default fixture. | Black status remains: [04](COMMUNITY-033-04-dark-default-mounted-task-still-unreadable.png), 08:19:59.560. Candidate removed. This is failed evidence, not final source. |
| COMMUNITY-033 / 08:42–08:43, committed 607e3713 | Fresh guarded System/Dark/Default startup. Tap topic 9001 at (180,606), expect local save warning without losing topic. | Startup status readable. Navigation Not Saved, Retry and the same topic remain visible with white status: [05](COMMUNITY-033-05-committed-dark-default-recovery.png), 08:43:12.202. |
| COMMUNITY-033, SETTINGS-001 / 08:43, committed | Tap Retry at (136,475); inspect same topic with warning gone; tap Done at (311,183). | Today appears, white status and pink selected Today retained: [06](SETTINGS-001-06-committed-dark-default-dismissed-root.png), 08:43:43.521. This accepts status correction, not the full floating-bar contrast. |
| SETTINGS-001 / 08:44–08:49, committed | Tap Settings (303,780), open Theme (106,327), choose Light; visit Lessons, return Settings, choose Dark then System. Change device Light then Dark. | Selected route preserved; status becomes black on Light and white on Dark. Native Light captured in [07](SETTINGS-001-07-committed-light-default-native-preference.png), 08:44:21.967. System visibly follows both device changes. Lesson Study 1/3 remains reachable; no lesson answer/quiz submitted. |
| COMMUNITY-033 / 08:49–08:50, committed | Relaunch same namespace without fault flag at Dark/Accessibility Medium; verify actual guards; inspect saved topic, tap Back (53,183), then Done (311,183). | Topic 9001 with 5 shown of 6 posts restores without warning; title wraps and status is readable: [08](COMMUNITY-033-08-committed-dark-axm-restored.png), 08:50:03.765. Back reaches Community list; Done reaches Today. |
| SETTINGS-001 / 08:50–08:51, committed | Visit Lessons at larger text, switch device Light then Dark while System remains selected; swipe study content (250,600)→(250,300); return Today. | Status remains readable on both Lesson appearances and at the scrolled edge. Today reveals unresolved bright-content bleed beneath the floating tab bar, reducing selected-tab contrast: [09](SETTINGS-001-09-committed-dark-axm-tab-contrast-gap.png), 08:51:09.117. This is an open visual defect, not a pass. |

The ninth capture documents a distinct unresolved defect after the startup repair; it is not a duplicate success image. No new rotation, complete touch-target, numeric contrast or spoken VoiceOver pass is claimed. CUA exposed Simulator chrome but not the app accessibility contents. Default and Accessibility Medium plus native/device Light/Dark transitions cover this bounded status behavior, not every screen or appearance combination. Keyboard interaction is outside this chrome-only repair.

## Focused automated and diagnostic evidence

The existing `test_communityNavigation_whenSaveFails_retryPreservesTopicAcrossRelaunch` now sets the device Dark but replaces the factory's forced app-appearance arguments with explicit System/fixture arguments. It preserves navigation-save failure, Retry, topic retention and same-partition relaunch assertions, and adds actual Done dismissal and Settings entry. It does **not** assert color or contrast.

`final-system-dark.xcresult`: exit 0, **1 passed, 0 failed/skipped**, test duration **62.41483008861542 seconds**, finish **08:40:45.618 UTC**. Full quiet log and result summary/tree were read. The three-target app/core/UI-test lane used `WaniKani-LocalKeyboardAudit`, `StrictFixtureAudit`, one owned destination, parallel testing disabled and only the named test. Existing manual-target-order warning remains. Final committed-source build-for-testing also exited 0. No full suite, clean build or newly executed lower-level test is claimed. Raw logs/results remain ignored under `.local/project-ops/dark-navigation-contrast`.

Unlike the preceding packet's missed test-process snapshot, both actual automated launches were captured here: PID1379 at 08:39:47.899 and PID3506 at 08:40:20.863, namespace `community-navigation-save-469669A3-D636-4F75-AAC6-A1AC827840B3`. Both had all three isolation fields and explicit fixture arguments; the second omitted failure/reset, and neither forced app Dark. This is separate from manual interaction evidence.

Diagnosis was not a linear proof of UIKit internals. A debugger attempt produced no usable traits. A temporary fixture-only view probe changed the symptom and therefore cannot establish the failing cause. A handler-only diagnostic on an intermediate candidate found Dark traits with white tab tint. Applying the color-scheme override to both navigation and tab bars introduced a white selected-tab regression; child/root tint experiments did not correct it and were removed. All probes, timers, lifecycle experiments and broad tint moves were removed before final automation and commit. Failed capture04 and ignored diagnostic logs remain preserved.

## Remaining gates

One independent reviewer inspected the production/test delta, this packet and all nine durable PNGs. No material finding remained; the reviewer confirmed the baseline/final status distinction, retained pink selection, visible defect in capture09 and absence of private data in the captures.

The final four-line production change is confined to RootAppView's primary-tab content: read the effective environment scheme, provide a visible screen-colored navigation/tab background, and apply the effective scheme to the navigation bar only. The existing outer pink tint and System's nil preferred scheme remain unchanged. The separate Community sheet, account construction, transport, persistence and startup lifecycle are not modified.

The status-bar subgate is manually accepted for the listed conditions. Full SETTINGS-001 and COMMUNITY-033 remain partial, with floating tab contrast, spoken VoiceOver, unsampled routes/orientations and the existing functional/comparison gaps still open. No exclusion or whole-item verdict promotion is inferred.

**Technical Analysis:** Startup-presented Community with System appearance reproduced dark status content on a dark background; manually presented Community and forced Dark did not. Explicit effective navigation-bar styling corrects the sampled startup/dismissal behavior without pinning System or changing navigation lifecycle. Leaving tab color scheme inherited avoids the candidate's selected-tint regression, but does not eliminate floating-bar content bleed.
