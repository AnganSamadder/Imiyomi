# Community Search continuation plan

Source inspected: canonical `680ef4f0`. Planning only. No source changes, new Computer Use observation, Simulator interaction, build, or test execution occurred. No inventory verdict changes.

Choose one journey: Topics/posts search through page two, same-partition offline relaunch and failed page-three continuation, then loaded relaunch and page-three completion. This uses existing fixture composition without a production key or live write. COMMUNITY-005, COMMUNITY-008, and COMMUNITY-020 remain partial; this slice cannot complete those whole requirements.

## Existing evidence and current gaps

The canonical [inventory](../../../apps/ios/designs/reference/parity/inventory.json) explicitly retains historical checkpoint values. COMMUNITY-005 records signed-out Helium Search observation on September 1 at 03:20 EDT, including compact-width search controls. COMMUNITY-024 and COMMUNITY-038 record the public `kanji` query and Topics/posts, Categories, and Users disclosure on August 31 at 22:02 EDT. Their referenced wave95/wave102 files are not present in the canonical tracked tree inspected here. These are inherited inventory descriptions, not independently reviewed screenshots or fresh final comparison.

COMMUNITY-008 records earlier page-two manual and offline-root restoration evidence, but leaves page three, retained failure/retry, and VoiceOver incomplete. COMMUNITY-005 also leaves Dark, keyboard dismissal/focus, relaunch, and final comparison incomplete. The [September 15 packet](../community-navigation-2026-09-15/README.md) retains actual public Helium topic/Back observations and root Search-control reachability, but does not establish this search-continuation journey.

Before native acceptance, use Helium read-only at [official Search](https://community.wanikani.com/search), repeat a safe public query such as `kanji`, inspect Topics/posts labels, result title/excerpt/author/category hierarchy, continuation behavior, and compact layout. Revisit it after the native walkthrough. Do not claim that the website's transient offline behavior was observed unless it actually was; fixture recovery is a native adaptation. Do not open login, profiles, Google fallback, or write controls.

## Fixture setup and source support

Use a fresh isolated namespace for this journey, preserving it across its relaunches. Root/QA must build and install the selected committed candidate in their scheduled lane and verify the actual fixture arguments, guards, and binary identity before interaction:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario communityLoaded
-FixtureCommunitySearchPaged
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=<unique synthetic journey namespace>
```

Fixture authentication is synthetic startup state, not Community production authorization. Reach Community through Settings if the fixture does not present it automatically. Select Search, retain Topics/posts, leave Advanced fields empty, and enter `fixture paged search`.

At the inspected commit, [RootAppRuntime](../../../apps/ios/WaniKani/AppFlow/RootAppRuntime.swift) supplies one uniquely identified result per page for this flag, with pages 1 through 3 and `hasMoreResults` false after page three. [CommunityHubView](../../../apps/ios/WaniKani/FeaturesApp/Community/Views/CommunityHubView.swift) routes keyboard Search, Load More Results, retained offline pagination, and Retry. Its identifiers include `community-search-field`, `community-search-submit`, `community-search-load-more`, and `community-search-load-more-retry`.

## Observable acceptance criteria

| IDs | Manual steps and expected result | Evidence to capture |
| --- | --- | --- |
| COMMUNITY-005 | Submit the query with keyboard Search. Inspect result 1, dismiss the keyboard, and reach continuation without losing the query or focus unexpectedly. | Query, Topics/posts scope, result metadata, keyboard steps and settled screen. |
| COMMUNITY-008 | Tap Load More Results once. Results 1 and 2 appear once each; the query remains and continuation stays available. | Two-result screen and interaction log, including scroll-position behavior. |
| COMMUNITY-005, COMMUNITY-020 | Relaunch the same namespace with only the scenario changed to `communityOffline`. Reopen Search and resubmit the identical query if necessary. Retain two cached results rather than replacing them with a blank error. | Actual relaunch configuration, retained query/results, freshness/error presentation. Do not assume automatic selected-section restoration. |
| COMMUNITY-008, COMMUNITY-020 | Tap continuation, then Retry while still offline. Both attempts preserve the two results and show reachable offline recovery; no duplicate row or apparent successful page-three load. | Error and retry screenshots, exact controls exercised. Repeated offline Retry must not be called successful recovery. |
| COMMUNITY-005, COMMUNITY-008 | Relaunch with `communityLoaded` in the same namespace, resubmit the same query if needed, and load remaining pages. End with results 1, 2, and 3 exactly once and no Load More Results control. | Final exhausted screen and observed restoration behavior. Source does not establish that a refreshed first page preserves prior page count, so record whether page two must be loaded again. |

Run these criteria in Light/Default, Dark/Default, and Accessibility Medium. Manually check wrapping, scroll reachability, contrast, keyboard dismissal, and VoiceOver naming/order for the query field, scope picker, result card, continuation, and Retry. Record the supported device/orientation contract without inferring untested variants. Use screenshots named with the applicable inventory IDs and log exact commit, device/OS, fixture, steps, result, and comparison reference.

The existing `test_fixtureCommunitySearch_whenRootReconstructs_restoresPageTwoAndRequestsPageThreeOffline` in [AppContainerTests](../../../apps/ios/WaniKaniTests/ViewModelTests/AppContainerTests.swift) already covers the reconstruction/request boundary through injected dependencies. It was source-inspected, not rerun here. Reuse this focused contract at integration if product changes require it; add a new test only for a demonstrated failure. No new implementation is justified before the manual baseline.

## Technical Analysis

- Problem: existing search continuation and recovery code has incomplete current manual and visual evidence, despite a focused reconstruction contract.
- Solution: schedule this bounded fixture journey and fresh public Helium comparison. Keep production auth, composers, category/user search, advanced filters, rate limiting, and topic-detail acceptance outside this slice.
