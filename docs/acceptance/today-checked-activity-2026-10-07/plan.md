# Today checked retained activity

Baseline: `c97ff67f`; isolated branch `fix/today-checked-activity-20261007`. Scope is the production Dashboard repository read, not UI or shared persistence changes.

Inventory meanings were read from `apps/ios/designs/reference/parity/inventory.json`: `TODAY-012` Recent activity, `TODAY-017` Actionable-card navigation, `TODAY-029` Reviews Completed Today comparison. This change protects the counts/error prerequisite for these routes, not their navigation, visual or full widget parity.

The existing inventory records read-only Helium observation of the official Reviews Completed guide (`https://knowledge.wanikani.com/widgets/reviews-completed/`) for TODAY-029 at `2026-09-02T21:12:00-04:00`, and earlier dashboard/public-guide observation for TODAY-012/017. The referenced legacy wave packets are absent from this prepared checkout; this worker does not claim to have reopened them or freshly observed the website. Root supplies fresh rendered comparison after integration. The guide's previous-twenty-four-hour semantics must not be inferred to match the current calendar-yesterday implementation merely because the repository contracts pass; changing that comparison is outside this bounded repair.

The [retained-history criterion](../progress-retained-history-presentation-2026-10-06/plan.md) requires empty local history and read failure to stay distinct. The [Progress repair](../progress-local-activity-repair-2026-10-07/README.md) now exposes `fetchRetainedReviewActivityChecked()`. Today still calls `fetchDailyReviewCounts`, whose underlying read swallows failures and skips missing dates. Its existing public async-throwing repository boundary already permits a read error to propagate to the Dashboard ViewModel's failure/retained-snapshot behavior.

## Acceptance before implementation

1. A failing checked retained read throws its original error through `fetchDashboardProgress`, not a successful zero snapshot. The existing retained-read injection seam is used; no shared seam change is needed. This tests adoption of that seam, not an induced failure inside the old uninjectable SwiftData fetch.
2. A committed row with a missing completion date fails with the existing typed read error; it cannot silently disappear into zero counts.
3. Accepted ID-zero responses remain distinct stored events. Calendar.current day buckets and the inclusive `[previous day start, now]` range stay unchanged: today start and now count, previous-day start counts, earlier/future events do not. Reconstruction over the same in-memory store preserves the result; a prepared journal adds no count and stays unchanged. This is not a durable process-relaunch check.
4. No summary/API request, live store, credential source or account mutation occurs in these tests. Use an in-memory store, a fail-loud summary dependency and OS-denied network child with unique SwiftPM overlay/scratch paths and at most two jobs.

## Change and risk boundary

Only `DashboardRepository.swift`, NEW `DashboardLocalActivityRepositoryTests.swift`, and this evidence directory are owned. Reuse the checked retained projection without altering shared values, persistence, Progress, app composition, project files or UI. A malformed retained row anywhere in history will now fail this read, even if outside the two displayed days, because the shared checked projection validates all rows before date filtering. This intentionally follows Progress's conservative contract; it does not repair data or silently drop invalid rows. Other cached user/subject/assignment reads remain unchanged.

Manual Today → review activity, retained error/retry, light/dark/Dynamic Type/accessibility and website comparison remain root-owned and unverified by this worker. No inventory promotion or live mutation is authorized.

## Technical Analysis

- Problem: Today’s aggregate read converts storage errors and missing completion dates into plausible zero activity.
- Proposed solution: Build the same calendar-window aggregate from the existing checked retained activity projection and allow its errors to propagate. RED/GREEN result evidence will be recorded separately after execution.
