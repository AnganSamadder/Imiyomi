# Search refinement by subject type and level

This receipt records the first refinement delivery. [Bounded paging](../subject-search-pagination/README.md) subsequently made results beyond the 500-row ceiling reachable.

Search now applies a subject type and optional level to the complete submitted catalog query before ranking and the 500-result presentation limit. The default remains all types and levels. Changing a filter does not read the catalog or start a request. Displayed results identify their submitted filters while a different draft is visible. Search and Clear filters remain explicit actions.

The full match count and truncated-result explanation remain visible. Reaching matches beyond the cap without narrowing is the following batching slice; this receipt does not claim continuation. SRS filtering is unavailable because the existing catalog does not establish complete, current assignment stages.

## Data and recovery boundaries

Production search checks a captured account owner before reading, after background reads and network waits, and before saving a downloaded catalog. A retired response cannot repopulate the account store. A fresh background SwiftData context preserves read failures rather than treating them as an empty cache or triggering network fallback. Shared matching preserves exact/prefix/substring ranking and existing type/level/position/slug/ID ordering. No lesson/review serving or bounded bootstrap preview changes are included.

Search recovery format 2 records separate draft and submitted filter owners. Version 1 defaults to all filters. Both online restoration and the offline query importer accept the supported versions; offline import leaves the original online cooldown bytes unchanged. The offline reader keeps its separate immutable-generation access checks and UI. An older search adapter with only a truncated prefix refuses nondefault refinement instead of manufacturing zero matches.

## Automated checks

Candidate `f6d17e2`, based on accepted `8e5ab41`, November 7, 2026. Synthetic data and denied external transport; no live account/study/Community writes.

- Matcher RED 01: two methods failed with four issues while the filter was ignored. Matcher GREEN 02: nine Swift Testing methods passed after filtering before the cap.
- Core run 07: 16 XCTest and 25 Swift Testing methods passed, including 501 earlier radical matches plus a vocabulary target beyond the cap, checked-read failure propagation, account retirement during a held download, legacy corpus pagination/cancellation and query ownership. OS network-denial probe and positive-execution guard passed. A separate new adapter test in run 08 passed; this is not an additional full-suite run.
- Native recovery RED 05: literal version 1 import failed with four issues before shared version validation. Native run 06 then passed 16 XCTest and four Swift Testing methods, plus one UI journey in 60.138 seconds. Minima 20 unit / 1 UI and full wrapper/result/transport/runtime checks passed. The UI test selects Vocabulary / Level 1, searches, relaunches with those choices, then changes to Level 2 and keeps the old owner until explicit Search shows no matches.
- Native component run 07: the actual SwiftData refinement test passed in 0.539 seconds, minimum 1 unit / 0 UI, complete wrapper exit 0 and runtime/result guards. It is not a full 39-method component pass.
- The new four-method repository suite runs in the guarded Core lane. Its native SwiftData representative is selected in the component lane; the canonical fixture host continues to prohibit production construction. Default component selection/minimum increased 38 to 39, with an exact selector assertion. Entry-point regression checks passed.
- Added-line SwiftLint and adaptive foreground audit passed across 18 changed Swift files. Two independent actual-diff reviews found the version 1 import gap, now fixed; follow-up source reviews found no remaining actionable issue. The final test-lane delta was independently reviewed.

A shell-array typo prevented Core run 06 from starting. It was corrected before run 07; no tests from that zero-start attempt are counted.

- Strict fixture run 10 at `f6d17e2` passed 11 positive methods (46 parameterized cases) and two negative methods, zero failures/skips, both runtime/result guards passed. The search capability exercises a nondefault subject type and level and verifies all returned members match that owner.

## Manual acceptance

Standard Debug build 11 from committed `f6d17e2` was installed in place on the owned iPhone 17 Simulator. Fresh synthetic storage and account, external transport denied. No live account/study/Community writes or phone installation.

- Typing `room` left search idle. Explicit keyboard submission showed the fixture match.
- Selecting Kanji retained the earlier submitted owner and result until Search, then showed zero matches for Kanji. Clear filters retained that empty owner until Search restored the unfiltered match.
- Vocabulary + Level 1 composed correctly. Opening Room, using Back, dismissing Search and reopening preserved the query, both filters and the result. Relaunch persistence was exercised by the native UI test above.
- Light/Large and Dark/Accessibility Medium controls and results were inspected. Clear filters and Search were exercised at the larger size; captions, filter ownership and result content wrapped and remained reachable through scrolling. Light/Large was restored and device control closed.

| Light: filtered empty result and recovery | Dark / Accessibility Medium: scrolled controls and result |
| --- | --- |
| ![Kanji refinement shows zero matches while retaining the query and Clear filters](light-filter-empty.png) | ![Larger-text search ownership and results remain readable and scrollable](dark-results.png) |

This is focused acceptance, not a broad-suite, full accessibility or hardware claim. Largest text, VoiceOver, orientation, physical-device performance and OS effects were not tested. Existing unrelated failures remain recorded in [known broad failures](../test-foundation/known-broad-failures.md).

## Official reference

The public [WaniKani search page](https://www.wanikani.com/search) was compared in a fresh incognito browser without account access. Explicit submission retains the query and shows a match total and subject cards. Type/level refinement is a native adaptation, not a claim to expose account-only website/SRS filters. The [official API reference](https://docs.api.wanikani.com/20170710/#get-all-subjects) was also checked. Public full-catalog counts are not compared with synthetic fixture totals.
