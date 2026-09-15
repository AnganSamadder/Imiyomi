# Community related-topic recovery

Scope: COMMUNITY-006, COMMUNITY-020 and COMMUNITY-033. The native parent → related-topic offline → Retry → Back → Done journey works in the manual checks below. Re-entry and same-partition relaunch also work. This is bounded acceptance of existing product behavior, not a new native implementation or full Community parity. All three requirements remain partial.

## Source and isolation

Accepted product source: `cb74cc3f530d6446e2b3bc11cc4283a290482608`. The installed binary was built from product commit `461ea316a7e1bff92341e9615e733b33c74f5ec8`; later accepted commits changed only evidence. Its SHA-256 was checked before launch: `3476b96302f5884486b491a1090eb71272106bf18be55cfd4a84c4507d3d70af`. This slice changes only the existing Community UI test, not production source.

Device: owned iPhone 17 Simulator, iOS 26.0.1. Synthetic namespace `canonical-community-related-20260915`, no reset flag. Actual process 69213 used Default text; same-partition relaunch 70590 used Accessibility Medium. Before interaction, both processes' arguments and three allowlisted environment fields were verified:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario communityLoaded
-FixtureCommunityRelatedTopicOfflineOnce
-UIPreferredContentSizeCategoryName UICTContentSizeCategoryL
# Relaunch replaces the final value with UICTContentSizeCategoryAccessibilityM.
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=canonical-community-related-20260915
```

The later focused-test build recompiled the same product source, yielding installed dylib SHA-256 `18d6abd2ea440a222a2fe0a04c859c3fe51fc6a1775b98f3571a18656896fe47`. Additional edge-hit checks used that verified binary, the same manual namespace, and actual guarded processes 73320 and 73622. Binary identity is recorded separately rather than inferred from unchanged source.

The namespace network-violation marker was absent in the freshly resolved app data container after the initial walkthrough. This is a marker check, not exhaustive network auditing. No real token, private endpoint or live owner-account mutation was used. Website observations were public and signed out.

## Website comparison through Helium

September 15, 2026, approximately 07:12–07:15 UTC: opened the [official Community FAQ](https://community.wanikani.com/faq), which redirected to the [Welcome topic](https://community.wanikani.com/t/welcome-to-the-wanikani-community-please-read-this-first-%E2%9C%A8/8). Inspected the rendered title, lock/pin, author/date, rich post body and right-side 1/1 timeline. Scrolling to the end revealed Related topics with title/category, replies, views and activity columns. Clicking “Just a simple question” opened [topic 67575](https://community.wanikani.com/t/just-a-simple-question/67575), with its own title, category, posts and 1/5 timeline. The actual browser Back button restored the Welcome topic at its top. A preceding Alt+Left attempt did not navigate and is not credited.

Final sequential comparison at 07:23 UTC revisited the rendered related-topic table after the native walkthrough. Native cards preserve the title, replies, category and activity hierarchy in vertically stacked rows; this fixture does not establish related-topic view-count presentation. Native Back replaces browser history and Done dismisses the app's presented route. Both observed Back paths returned to the parent's top, not its former bottom position. Native child content replaces parent content and is not mixed with it.

The official transient offline screen was not observed. Child-error recovery is fixture-verified, not live-verified. No login, reply, like, bookmark or edit action was invoked; public reading may naturally affect public view counters. The browser's Restore pages popover obscured upper-right content, which was not credited. Native-app Computer Use supplied inline screenshots but no file-save operation; the URLs, timestamps and rendered observations above are the durable website evidence. No website PNG is claimed.

## Manual Simulator acceptance

All times below are September 15 UTC. Captures are raw screenshots of manually reached states, not XCTest attachments. CUA handled visible taps; the dedicated Simulator touch tool handled portrait scrolling. The app accessibility tree was unavailable through CUA, so no spoken VoiceOver or accessibility-hierarchy pass is inferred.

| IDs / time | Exact interaction and expected result | Observed result / evidence |
| --- | --- | --- |
| 006 / 07:16–07:18 | From presented Community, tap Fixture navigation and links. Scroll through its posts to Related Topics: seven forward portrait swipes, then a shorter reverse swipe to expose the first card. | Parent 9001 shows its own title, 5 shown of 6 posts and native rich-content fixture. Related-topic actions are reachable. |
| 020 / 07:18:06 | Tap Fixture related topic 1. Expect child-specific failure without parent content, with recovery and dismissal available. | Child 9101 title, Topic Is Offline and Retry Topic; Back/Done remain visible; no loaded parent posts. [01](COMMUNITY-020-01-light-default-child-offline.png), Light/Default. |
| 006, 020 / 07:18:25 | Tap Retry Topic once. | Child loads its own title, 1 shown of 2 posts and Fixture related post 1; error clears. [02](COMMUNITY-006-02-light-default-child-retried.png), Light/Default. |
| 006, 033 / 07:18:42 | Tap navigation Back. | Parent title, 5 shown of 6 posts and native rich-content body restored; no child content. [03](COMMUNITY-006-03-light-default-parent-restored.png), Light/Default. |
| 033 / 07:19–07:20 | Tap Done; tap Settings; four forward swipes overshoot Community, one reverse swipe locates Account and App; tap Community. | Done dismisses to Today. Settings re-entry restores the usable parent topic. No extra image: parent content matches 03. |
| 033 / 07:21:11 | Relaunch the same namespace without reset, using Accessibility Medium; set Dark appearance. | Parent navigation and content survive relaunch. Wrapped title, Back and Done remain readable. [04](COMMUNITY-033-04-dark-axm-relaunch-parent.png). |
| 033 / 07:21–07:22 | Tap Back, inspect Community root, then tap Done. | Root shows vertically arranged Latest/Top/Categories/Search controls. Done dismisses to Today, the fixture's startup tab; Settings-tab restoration is not claimed. |
| 033 / 07:31–07:32 | Same-partition relaunch at Dark/Accessibility Medium. Inspect root, then tap the visible upper edge of Done at host coordinate (308,170). | Community dismisses to Today. [05](COMMUNITY-033-05-dark-axm-root-edge-dismissed.png), captured 07:32:03. |
| 033 / 07:32–07:33 | Relaunch again; one forward swipe reaches the parent topic. Tap it, inspect the pushed topic, then tap the same visible upper edge of Done. | Pushed topic dismisses to Today. No duplicate image: result matches 05. This tests one visually located edge point on each screen, not the entire 44-point target or the exact historical device-coordinate failure. |

No keyboard was used in this navigation-only path. The Dark captures have nearly black system status-bar content on the dark background; that remains an open visual finding. Capture 05 also shows poor tab-bar label contrast/content separation. The sampled current upper-edge taps pass, but the historical failure remains preserved and the full touch area and entire Dark/large-text scrolled topic are not certified.

## Focused automated check

The existing `test_communityFixture_topicCardOpensNativeDetailFromPresentedRoute` now explicitly selects fixture authentication, network denial and a unique namespace, then covers related-topic offline recovery, Retry, parent restoration and actual Done dismissal. The strict assertions are retained; no production dependency or fixture contract changes. Final test-source Git blob: `d1bc4122cf55fcd08a253c442df8b50a51010034`, path `apps/ios/WaniKaniUITests/WaniKaniUITests.swift`.

First run: `focused-entry.xcresult`, exit 65, one failed/zero passed/zero skipped, 77.3752720356 seconds; finished 07:30:06 UTC. It reached the parent, scrolled to the related action, passed child offline/Retry/content assertions, then failed before Back because the test queried `Back` while the actual element identifier is `BackButton` with label `Topic`. Actual process 72558 had all explicit fixture arguments and all three guards verified; its namespace was `community-related-398C233C-2005-4B12-9D73-EF95E4DB1DD5`. Full quiet log, result summary/tree and activity titles were read. This is not a native Back failure or a passing test.

One targeted correction changes only the lookup to the observed `BackButton` identifier. The corrected build-for-testing passed. The single rerun, `focused-corrected.xcresult`, exited 0: one passed/zero failed/zero skipped, 83.9384909868 seconds; finished 07:34:57 UTC. It covers the complete test sequence through parent restoration and actual Done dismissal. Actual process 74025 had the explicit fixture arguments and all three guards verified; namespace `community-related-615ACFD6-B0B7-4417-8033-1888DE0907DE`. Full logs and result summaries/trees were read. No assertion was weakened, no second troubleshooting cycle or full-suite run was performed.

Raw results remain ignored under `.local/project-ops/community-navigation`. The existing lower-level `test_loadTopic_whenRelatedChildFailsAndRetries_backReloadsParentWithoutCrossTopicContent` was source-inspected, not rerun. No red/green product-fix claim applies: the manual baseline already passed the scoped journey.

## Review and remaining gates

One independent reviewer inspected the test diff, all five captures and the final result/edge-check claims. No blocking issue was found; the selector correction, failed-before record, passing rerun and visual limitations remain explicit. This packet does not promote inherited inventory verdicts or subgates. Whole-item gaps include top-reply filters, exact post anchors, other offline/server/rate-limit cases, navigation-save recovery, full rich-content/metadata parity, Dark status/tab-bar contrast and spoken VoiceOver. The current sampled edge taps do not establish the full Done hit-target contract. No exclusion is approved or inferred.

**Technical Analysis:** Existing native navigation correctly clears parent detail when a related request fails, retries that child, reloads the parent on Back and dismisses the presented route. This slice adds focused test coverage and explicit test isolation; it does not change product behavior.
