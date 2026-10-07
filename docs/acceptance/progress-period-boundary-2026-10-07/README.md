# Progress calendar-period boundary repair

Source/test commit: `8f56dbc3`, based on integrated `f841c43c3cda0b67573dfda88d7b7dca1e96c8b9`. The baseline `ProgressSnapshot.swift` blob is `2e93b57b6e8579df5dee568eb67fea921b965abc`.

One executed fixed-UTC contract reproduced double attribution at midnight before the production change. The filter now uses `start <= completedAt < end`. Date-range construction, All Time's range, persisted data, repository reads and accuracy calculation are unchanged. This is the native calendar-derived Today / previous-calendar-day boundary; it does not establish equivalence to the website's previous-24-hours comparison.

## Executed contract

Method: `ProgressSnapshotTests.test_summary_whenReviewCompletesAtDayStart_attributesOnlyToCurrentPeriod`, in `apps/ios/WaniKaniTests/ModelsTests/ProgressSnapshotTests.swift`.

The calendar is Gregorian UTC, now is `2026-08-13T12:00:00Z`, and account origin is August 1. Two retained radical reviews share known one-question shape: one at `2026-08-13T00:00:00Z` with one incorrect meaning answer, and one a second earlier with no incorrect answers. No other events or assignments are supplied.

| Summary | Expected / GREEN count and accuracy | Baseline RED count and accuracy |
| --- | --- | --- |
| Today | 1 / 50% | 1 / 50% |
| Previous calendar day | 1 / 100% | 2 / 67% |
| All Time | 2 / 67% | 2 / 67% |

The exact same test source ran in RED and GREEN, SHA-256 `3e1b04acb24de69e87773703ca9cf7083ff480fe3522ca00ade6a4a94591de3c`. Six assertions cover count/accuracy attribution and All Time preservation. RED failed on the previous count and previous accuracy, not compilation or test setup.

- [Complete RED output](red.log): exit 1, one XCTest method, two assertion failures.
- [Complete GREEN output](green.log): exit 0, the same one XCTest method, zero failures.
- [Complete neighboring GREEN output](neighboring-green.log): exit 0, seven snapshot XCTest methods and eight retained-activity Swift Testing declarations, representing thirteen Swift Testing cases, all passed.

The RED/GREEN logs also contain a Swift Testing run with zero tests. That is not the boundary contract; the XCTest section records the actual executed method. Neighboring retained-activity checks protect known/unknown question-shape accuracy, supported-statistics-only fetching, checked read failures, malformed facts and retained-account clearing. Only the boundary regression was added; neighboring sources were not edited.

Log SHA-256 values: RED `f9ce453e39145f702da361b3206c34dd7447280590239d8a9ddd65c06264eb9f`, GREEN `107afca50f9c26bd615d63434d0c06f51b2bd38944415c1e3ba1bc55fce980ee`, neighboring GREEN `f9627eca42cd0cce63b3792d36688dc99559913ce3fed83889ac2eafd1fdf20f`.

## Reproduction and limits

Worktree: `/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/progress-period-boundary-20261007`, branch `fix/progress-period-boundary-20261007`. The ignored local overlay `.local/project-ops/progress-period-boundary-core-20261007` follows the existing compatible macOS overlay: a local dependency on `../../../apps/ios`, product `WaniKaniCore`, macOS 14 and Swift 5 language mode, with symlinks to the actual test sources. Scratch/build output is unique to this overlay. No network dependency was added.

Exact RED invocation from that worktree:

```sh
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' /usr/bin/env -u WANIKANI_NETWORK_DENY_ALL -u WANIKANI_UI_TESTING -u WANIKANI_UI_TEST_RUN_ID python3 scripts/probe-network-denial.py swift test --disable-sandbox --package-path .local/project-ops/progress-period-boundary-core-20261007 --scratch-path .local/project-ops/progress-period-boundary-core-20261007/.build --jobs 2 --filter ProgressSnapshotTests/test_summary_whenReviewCompletesAtDayStart_attributesOnlyToCurrentPeriod > .local/project-ops/progress-period-boundary-core-20261007/red.log 2>&1
```

GREEN used the same invocation with `green.log`. Neighboring GREEN added the existing retained-activity repository test source to the overlay, used filter `'ProgressSnapshotTests|ProgressLocalActivityRepositoryTests'` and output `neighboring-green.log`. Every process confirmed OS-level network permission denial with `errno=1`; application fixture selectors were removed only in that denied child. Logs identify Testing Library 1085 and `arm64e-apple-macos14.0`.

The shared period filter feeds every `ProgressSnapshot` period summary. Production `ProgressRepository` constructs that snapshot, and the overview consumes `summary(for:)`. The fix makes the shared filter half-open without changing how any period's endpoints are calculated. All Time's two-event count/accuracy are verified here; other exact-boundary cases, future-event policy, DST/time-zone cases and additional periods were not expanded or claimed tested.

This packet proves the focused Core calculation and nearby contracts on the installed macOS runtime. It does not prove iOS rendering, a coherent ordinary-account history, complete API review history or website parity. No Xcode, Simulator, Helium, live account, credentials, UI source, inventory/evidence index or push was used. Root decides integration and any manual diagnostic after the current QA lane. Source diff and staged checks passed; no acceptance verdict is promoted.

## Technical Analysis

- **Problem:** `DateInterval.contains` admitted the shared midnight endpoint into both adjacent summaries, inflating the previous count and changing its accuracy.
- **Solution:** Select retained events with an inclusive start and exclusive end. The actual failing one-method contract turns GREEN while date-range construction and its All Time expectations remain unchanged.
