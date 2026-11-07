# Bounded subject search paging

Search can now reach matches beyond the former 500-result ceiling. Previous results and Next results show windows of at most 100 rows, with the full total and current range. Type and level filters still apply before ranking. SRS filtering remains unavailable with its existing explanation.

## Ownership and recovery

Each repository keeps an in-memory search frame. Before every forward or backward page, production search reads a checked background projection and compares catalog content, source update metadata, assignment values, submitted query, filters and captured locale. A changed frame requires Search again. Continuation never downloads the catalog.

The current window stays visible during a local page failure. Retry page is explicit. A reported 429 uses the existing shared wait deadline, including draft edits and relaunch. Editing a query or filter retires paging even if edited back. Detail Back and dismiss/reopen retain the current window. Relaunch restores the query and filters, then searches the current first window. Cursors and loaded row counts are not persisted.

Offline paging uses one held published reader and generation. Reader authority and App admission checks remain before and after awaited reads. Pending work, revoked or expired access, and account replacement deny publication. A newer publication in the same authority epoch does not mix its content into the held reader.

The canonical high-workload fixture now has 620 subjects, including 300 locked references without assignments. Its existing 320 assignments, 80 lessons, 200 due reviews and 240-review horizon remain unchanged. Fixture seed revision 2 refuses preserved nil and revision-1 admissions before writes. This changes synthetic QA data only.

## Verification

Code source: `17749d300c497bc430220cab3ba9932f62713950`.

- The initial frame-context regression executed six Swift Testing methods. Three failed with eight issues before exact content, query, filter and locale validation was added.
- Guarded Core run 05 passed 36 XCTest and 38 Swift Testing methods. It covers matching/ranking, traversal of all 620 results without duplicate or skipped identities, frame retirement, repository ownership, local failures without download, immutable offline generations, revocation and expiry. After the final fixture-type correction, focused Core run 06 passed 24 XCTest and seven Swift Testing methods. Both deny-transport probes and wrappers passed. These are separate runs, not cumulative suite totals.
- Native run 07 at the committed source passed nine XCTest and 11 Swift Testing methods. Minimum 20 unit / 0 UI, result validation, denied transport and runtime-warning checks passed. Cases include held page retirement, rate-limit reconstruction, old fixture byte preservation, offline admission changes and existing recovery neighbors.
- Native run 06 passed 15 unit methods and one UI journey in 80.265 seconds, with minimum 15 unit / 1 UI and the full wrapper. It traversed to page six, opened definition 9180, returned to the same window, moved backward and relaunched into the first window. This run preceded the final formatting, recovery-helper extraction and SwiftPM exclusion cleanup. Native run 07 rechecked the affected model and recovery behavior afterward.
- Native component run 08 passed the actual SwiftData paging test in 0.476 seconds, minimum 1 unit / 0 UI and complete wrapper checks. It proves that an assignment stage change from 2 to 3 retires the frame even though both stages share the same coarse catalog state. This is not a full 40-method component pass.
- The component plan adds that exact representative and raises its default count and guard from 39 to 40. Test-entrypoint self-checks passed. The canonical fixture host still denies production construction; the repository suite remains in guarded Core coverage.
- Strict fixture run 09 passed 11 positive methods with 46 parameterized cases and two negative methods, zero skips or failures. Both runtime/result guards passed.
- Added-line SwiftLint and the adaptive foreground audit passed across 26 changed Swift files. Independent safety and integration reviews found one SwiftPM exclusion omission, now fixed. Final integration review approved the source.

Native run 04 passed the 12 methods it executed, but its wrapper rejected the minimum of 13. One Swift Testing selector lacked `()`. The corrected selector runs in 06 and 07. Run 04 is not counted as a wrapper pass.

## Manual acceptance

The standard Debug Simulator app was built from `17749d3`. Manual interaction used the owned iPhone SE Simulator on iOS 26.0, fresh synthetic account storage and denied external transport. The original owned iPhone 17 Simulator's device-control runner failed to connect. Its app session and all other devices were preserved; no shared service restart was used.

Typing `Fixture` left search idle. Keyboard submission found 620 matches. Next reached page six and definition 9180; Back retained results 501 through 600. The last window showed 601 through 620 with Next disabled. Previous returned to page six.

Dark / Accessibility Medium kept the range readable and stacked Previous / Next vertically. Both controls worked. Selecting Kanji retained the old page and submitted owner, disabled paging and offered Search again. Explicit submission showed an empty Kanji result. Clear filters retained that empty owner until Search restored the first window. Done, Today, and reopening Search retained page two. Light / Large was restored and device control closed.

| Light / Large, page two | Dark / Accessibility Medium, page six |
| --- | --- |
| ![Search shows results 101 through 200 of 620 with both page controls](light-page-two.png) | ![Larger text shows results 501 through 600 with vertically stacked page controls](dark-large-page-six.png) |

The standard Simulator artifact used bundle `com.angansamadder.wanikani`. Its app debug-library SHA-256 was `11bb27eba7b49ffcdeca4ab05a1b129fa0736cb2ca18e5eb2087c7fa10294bf2`; the Core framework SHA-256 was `a2889def462325362cb0154895858b364a246142d19987e16aef487987e50d1c`.

This receipt does not establish a full-suite, VoiceOver, orientation, largest-text, physical performance or phone-install result. Relaunch was exercised by the UI test, not repeated manually. Existing unrelated broad failures remain in [the test-foundation receipt](../test-foundation/known-broad-failures.md).

The [earlier refinement receipt](../subject-search-refinement/README.md) records the public WaniKani search and API reference comparison. The 100-row window is a native presentation choice. No offline SRS queue, recent-query list or live account write is included.
