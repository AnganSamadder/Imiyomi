# Bounded design: retained local review activity in Progress

Status: proposal only; no source or test implementation authorized by this document.

Source inspected: integration HEAD `dd5d9a7c444acf8011bbb0ef5df03fc008de04e2`, October 6, 2026. The integration owner's in-progress AppContainer/project changes were not edited. This plan follows [the API-limit investigation](../progress-history-api-limit-2026-10-06/plan.md). No new website, API, Simulator, or build observation was performed.

## Intended outcome and safety facts

Progress should include confirmed review activity already retained in this account's local store. It must neither infer acceptance from pending work nor claim that retained events are the website's complete history.

Two invariants govern the change:

1. Only committed historical review rows supply activity. Prepared, retryable, reconciliation-required, and accepted-but-not-finalized mutation journals do not enter the projection.
2. Fetch failure, empty retained history, and unavailable complete account history are different states. None may be silently converted into another.

Scope: the local omission affecting `PROGRESS-007`, `PROGRESS-012`–`017`, `PROGRESS-022`–`024`, `PROGRESS-028`–`030`, `PROGRESS-035`, and continuity from `TODAY-012`, `TODAY-017`, `TODAY-029`. Empty/origin semantics touch `PROGRESS-009`, `PROGRESS-010`, `PROGRESS-036`. Other affected presentation requirements remain listed in the preceding investigation. No requirement is promoted here.

## Existing boundaries

- `ProgressRepository.fetchProgress` reads the deprecated Reviews collection and passes that empty result directly to `ProgressSnapshot`. It does not project `PersistentReview` rows.
- `PersistenceManager.saveSubmittedReview` writes accepted POST results with negative local storage IDs. `finalizeAcceptedReviewMutation` inserts historical activity, updates the assignment, and removes pending/journal state in one save, rolling back on failure.
- `insertSubmittedReviewIfNeeded` checks assignment ID, completion timestamp, and both incorrect-answer counts. It does not use the server Review ID, which is always `0` for current submissions.
- `PersistentReview` contains assignment/subject IDs, completion date, SRS stages, and error counts. It lacks the complete remote envelope and spaced-repetition-system ID.
- `ReviewHistoryRepository.fetchDailyReviewCounts` supplies Today but loses the per-event error counts needed by Progress percentages. Its underlying read also currently swallows storage failures. Reusing that aggregate alone is insufficient.
- `ProgressSnapshotTests.test_init_aggregatesLevelSRSAndActivityMetrics` already checks daily activity, study-day count, period count, and correctness from supplied `ReviewData`. It does not test production repository selection of local activity. No existing dedicated `ProgressRepository` test was found in the inspected repository tests.

## Smallest immutable representation

Proposed value type, with a final name chosen by the shared-type owner:

```swift
struct RetainedReviewActivity: Sendable, Hashable {
    let assignmentID: Int
    let subjectID: Int
    let completedAt: Date
    let incorrectMeaningAnswers: Int
    let incorrectReadingAnswers: Int
}
```

These five fields are persisted facts. No server Review ID, URL, SRS-system ID, invented SRS metadata, acceptance guess, or current date is needed. This value is not a remote `Review` and should not pretend to be one. It need not conform to `Identifiable`.

Add a checked `@MainActor` persistence projection returning these values, not managed SwiftData objects. Use the current account-owned manager, never a singleton. All stored historical rows are eligible, including retained older API history; avoid filtering on the negative-ID convention because that would discard valid historical rows. The label must therefore say retained local history, not assert every row originated on this device. The store currently has no provenance/completeness field capable of proving that stronger claim.

Missing completion dates or invalid counts must not become invented activity. Preferred bounded behavior: fail the activity read with a typed incomplete/invalid-history error, retaining any already rendered snapshot. Do not silently drop malformed rows and present a complete-looking zero. No storage migration or repair is proposed.

Give `ProgressSnapshot` an activity-based calculation path. Preserve its existing `reviews:` initializer as a delegating adapter for callers/tests that already possess genuine Review data, if needed to avoid a broad fixture rewrite. Both paths must use the same calculation logic; do not duplicate period algorithms. Add explicit history coverage to the snapshot/presentation contract. Compatibility defaults must mean unspecified/partial coverage, never complete account history.

Current period accuracy assumes any non-radical has two questions. When wiring retained events, do not reinforce that guess: a known radical or kana-vocabulary subject has one question, a known kanji/vocabulary subject has meaning and reading. If subject type is unavailable, completed-review counts remain known but the period's accuracy is unavailable rather than calculated with an invented denominator. This is a narrow correctness guard at the new projection boundary, not a request to rewrite answer grading.

## Deduplication and interruption semantics

Keep the accepted mutation transaction as the write authority; do not write new activity from a Progress fetch or combine mutation journals with history rows. Before successful local finalization, a confirmed remote result can still be awaiting local save and is intentionally absent from this historical projection. After successful finalization, the saved row supplies one event across repository reconstruction.

Do not deduplicate reads by subject, calendar day, or server ID `0`: each would discard legitimate repeated reviews. Do not add a second timestamp-based reconciliation algorithm. The existing frozen-payload finalizer owns duplicate prevention. If an older API row and local row might represent the same historical event, preserve the existing finalizer's behavior and partial-history qualification; this slice cannot infer universal historical identity or clean old records safely.

An uncertain response-loss journal remains excluded and non-POSTable. A failed accepted-marker write must not be reinterpreted by Progress. The existing conservative recovery limitation remains. Clearing account data removes history; it does not warrant downloading or reconstructing unavailable website events.

## Repository and failure behavior

The production repository should read checked local activity and fetch supported review statistics for critical items; it should stop requesting or saving the deprecated Reviews collection. Preserve existing account scope, cancellation, and route refresh ownership. No additional network client or endpoint is needed.

For the first bounded repair, a statistics failure may continue to fail the fetch under the existing route behavior; splitting independently refreshed cards is outside scope. A local activity read failure must also propagate, not become `[]`. Existing ViewModel refresh retains a previous snapshot when requested; initial-load failure remains an error. Verify these existing behaviors rather than silently broadening the repository contract.

Proposed coverage wording: “Review activity retained on this device. Reviews completed elsewhere or before local history was saved may be missing.” Use “No locally saved review activity” for an empty journal, distinct from a verified new account with no study activity. “All Time” means all retained activity, not all website history. Account creation may be shown as an account fact, but not as proof that the local event coverage starts then. Keep production Study Streak history unavailable.

## Meaningful failing-before seam

Create one new Swift Testing suite, `ProgressLocalActivityRepositoryTests`, through the existing public repository boundary:

1. Use `PersistenceManager(inMemory: true)` and isolated injected preferences. Seed one genuine synthetic accepted ID-0 Review with a fixed completion time through `saveSubmittedReview` (or the existing accepted-finalization helper for the interruption check). Save its known radical subject so its one-question accuracy is defined.
2. Inject `WaniKaniAPI` with a route-aware in-process mock `NetworkClient`: `/reviews` returns an empty collection and `/review_statistics` returns a known empty or critical-item fixture. Fail on any other request. Use a synthetic token string, no real credentials or network session. Do not run this production-component contract test inside the fixture-root process that rightly forbids constructing production dependencies.
3. Call `fetchProgress(now:)`. Assert one completed local review, the matching daily activity, and expected error-count accuracy. Current code should produce zero completed reviews and no review day, which is the intended red result. Let the mock accept the deprecated GET for this initial red run so a transport rejection does not mask the projection defect.
4. After the repair, additionally assert no `/reviews` request and that statistics still arrive through their supported endpoint. Reconstruct only the repository over the same isolated store to check retained input; do not describe that as a full disk/process relaunch test.

No test has been written or run. The expected failure above is source-derived, not a captured failing test. Avoid a test-only duplicated calculator, production guard bypass, network fallback, or a new broad harness. A narrow internal injectable fetch closure, following the existing checked Recent Mistakes read pattern, is sufficient for the storage-error case if the owner approves it.

## Six proposed acceptance checks

1. **Retained event:** a committed accepted ID-0 review appears in Progress with the expected day/count/accuracy while the old remote Reviews result is empty; Today and Progress agree on their shared day.
2. **Confirmed only:** repository reconstruction preserves that event; prepared/retryable/unknown and accepted-but-not-finalized journals alone do not add activity.
3. **Finalization boundary:** failure before local commit leaves no historical event; successful recovery adds one event without another POST, and stale/repeated finalization cannot add a second. Reuse existing focused mutation tests where they cover this exact boundary.
4. **Empty/error/coverage:** empty retained data is explicitly partial/local; a checked store error propagates and does not erase a retained screen snapshot or assert zero history.
5. **Calculation inputs:** known one-question and two-question subjects preserve meaningful period/error-count calculations; missing question shape keeps counts but withholds accuracy. No synthetic Review identity/SRS metadata is introduced.
6. **Isolation/lifecycle/requests:** account clear yields no prior-account events; the repaired fetch makes no deprecated Reviews request, still reads supported statistics, and has no real token or outbound transport in its contract tests.

Manual Today → Progress, refresh/relaunch, loading/error/empty and coverage-label checks remain integration gates after implementation. This source-only design provides no new manual, appearance, Dynamic Type, accessibility, or website-comparison evidence.

## File ownership proposal

| Owner | Proposed files and responsibility |
| --- | --- |
| Root/shared integrator | New immutable activity/coverage value, `Persistence/ProgressSnapshot.swift`, checked read and test seam in `Persistence/PersistenceManager.swift`; no schema migration expected. |
| Root/production integrator | `Repositories/Implementations/ProgressRepository.swift`, any interface documentation, production composition and generated project inclusion if needed. No additional production dependency in fixture factories. |
| Dedicated test worker after approval | NEW `WaniKaniTests/RepositoryTests/ProgressLocalActivityRepositoryTests.swift` only; focused baseline red/green execution coordinated through the root's expensive lane. Existing calculation/journal tests are neighboring checks, not files to refactor. |
| Progress/Today UI owner after contract agreement | Coverage and freshness presentation only in Statistics/Dashboard views; no unrelated layout changes. |
| Independent manual QA | Fixture interactions and evidence, after a committed build; no overlap with the current Extra Study/spacing gate. |

## Technical Analysis

- **Problem:** Production Progress ignores committed local review rows and trusts a deprecated empty history read. Its current remote Review input is also too broad for the facts retained locally.
- **Proposed solution:** Project immutable retained activity facts through a checked account-owned read, use one calculation path, and carry explicit incomplete coverage. Complete website history and response-loss reconciliation remain unavailable; neither is solved by this local repair.
