# Progress refresh on route re-entry

October 6, 2026. Base `6c93d03e`. Supporting IDs: PROGRESS-005/013/014/018 and TODAY-010/016. Branch `fix/progress-route-entry-refresh-20261006` preserves the preceding view-repair branches.

## Reproduction and safety facts

Independent manual QA on committed `e1c42339` first visited active-account Progress with Apprentice 10 and Completed 18. After one confirmed Ground lesson and Part review, Today reported two lessons, eleven reviews and Completed 19 after refresh. Re-entering through View item spread details retained Progress 10/18. Explicit Progress Refresh repaired it to Apprentice 11, split seven radicals/four kanji, and Completed 19. The cached tab's `.task` called `load()`, which returned once state was no longer idle. This worker did not perform that interaction.

QA observed the public Item Spread guide in Helium at approximately 19:03–19:04 UTC; earlier rendered comparisons are recorded in the stage-details and confirmed-account packets. This worker does not claim a fresh website observation or live-account mutation.

Two safety facts govern the change. Route reads must not overlap merely because a tab is re-entered, and cancellation must not publish an old snapshot or keep a cancelled waiter attached to a held request. Snapshot freshness remains the repository's supplied `lastSyncDate`; this is not a full synchronization.

Correction to the initial assignment: production `ProgressRepository.fetchProgress` is not cache-only. It reads cached assignments/subjects, performs the existing Review and Review Statistic GETs and saves returned review history locally. Automatic route-entry reads can therefore increase GET pagination, rate-limit exposure and ordinary error frequency. The change must preserve duplicate-request guards, cancellation and retained-content errors. No production network call is authorized for verification. The injected fixture repository remains hermetic.

## API and file ownership

- The feature view gains `isRouteActive: Bool = true`. Root owns the call-site change `isRouteActive: selectedTab == .statistics` in `RootAppView`; the worker does not edit that file.
- A cancellable `.task(id: isRouteActive)` calls `loadForRouteEntry()` only for the active route, then focuses any requested destination. No unstructured `onAppear` load is added.
- The ViewModel uses the existing initial-load and refresh paths. Concurrent route entries join the current request. If that request was cancelled, an active waiter rereads; ordinary failure does not auto-loop. Cancelling a waiter removes and resumes it independently of the held repository operation.
- Existing generation checks remain authoritative. Completion of an older read cannot clear a newer read's refresh indicator or overwrite its snapshot. All ViewModel state stays on MainActor; a small private actor owns only completion waiters.
- Worker files are the two Statistics view/ViewModel files, new `ProgressRouteEntryTests.swift` and this plan. Root owns project registration, routing, fixture composition, shared persistence and evidence indexing.

## Written acceptance criteria

1. First active entry loads once. Inactive preloaded tabs do not fetch. Re-entry with a previous snapshot reads the repository and updates counts/history automatically without requiring the Refresh button.
2. Reproduce the QA journey after integration: visit Progress, complete one fixture lesson and one fixture review exactly once, then return through Today's Item Spread action. Progress must show the repository's new SRS split and Completed count, while `lastSyncDate` remains unchanged unless a genuine repository synchronization changed it.
3. Retain the user's selected level, Table/Graph mode, review-period configuration, Heat Map mode/theme and any still-valid Heat Map selection across that read. Opening/dismissing a sheet while the same tab stays active must not itself act like a route change.
4. On a failed re-entry read, keep the existing snapshot and loaded content with the existing error/Retry behavior. Do not loop automatically on ordinary errors. First-load failure stays retryable without inventing content.
5. Rapidly leave/return during a held read. No simultaneous duplicate reads; a cancelled stale response must not publish. A cancelled waiter must finish before the old held request is released. A later active entry must obtain a fresh result after the cancelled owner unwinds. An older completion must not clear a newer refresh indicator.
6. Manually repeat re-entry, destination scrolling, retained error, rapid tabs and sheet dismissal in Light/Default, Dark/Default and Accessibility Medium on a committed guarded build. Record screenshots, app SHA, fixture namespace, exact taps, keyboard/focus and representative authorized VoiceOver observations. Recompare with the read-only public guide; do not submit anything to the live account.

## Test-before-fix boundary

The first commit adds three source-only Swift Testing regressions. A local helper initially invokes the existing `load()` entry behavior so the root can run a behavioral red without a missing-symbol compile error. The implementation commit changes only that helper's dispatch to `loadForRouteEntry()` while keeping the observable assertions. The tests cover refreshed snapshot/unchanged sync/configuration, retained-content failure, and cancelled held-read re-entry with a cancelled waiter. No test is executed by this worker while QA owns the lane. Root must record actual failing-before and passing-after outputs; these authored tests are not a pass.

## Technical Analysis

The repository can already return updated account data, as explicit manual Refresh demonstrated. The missing step is active-route invalidation of the retained ViewModel snapshot. An explicit root-owned route-active input supplies that trigger; generation-aware request completion coordinates cancellation without creating a background polling loop or changing account data rules.
