# Critical-persona shared-statistics contract

Subsequent root execution: [actual one-method baseline](executed-red/README.md)
failed with 42 assertions on October 8. [Official observation](official-observation.md)
and the [bounded repair plan](repair-plan.md) now record their own source limits.
The preparation status below describes this note's original boundary, not current
execution or parity acceptance.

Status: **prepared, unexecuted**. No platform implementation, compilation, RED/GREEN result, website observation, manual Simulator evidence or parity promotion.

Base: exact `origin/main` commit `784e61d3b4f7596eea987d8ea65733532e90e991`, read October 7, 2026. Isolated branch `test/fixture-critical-account-contract-20261007`. The accepted Today worktree and all other worktrees are unchanged.

The full [current readiness plan](../fixture-persona-readiness-current-2026-10-06/plan.md) and its preceding [readiness note](../fixture-persona-readiness-2026-10-06/note.md) were read. Their line numbers describe older checkpoints; the symbol traces below describe this base. The new-user repair is already in the base and is not reimplemented here.

## Inventory and bounded outcome

Exact meanings from `apps/ios/designs/reference/parity/inventory.json`:

- `TODAY-011`: Apprentice and critical-condition information.
- `PROGRESS-006`: Critical and weak items.
- `SUBJECT-037`: Subject answer accuracy and streak statistics.

The contract covers the shared fixture-data prerequisite: identity 301 must carry one explicit low-accuracy statistic and one assignment across Progress, Subject Detail and Today. It does not verify full critical-information UI, links, labels, filters, accessibility, or website lifetime-history recovery. No other subject-statistics child is defined in the inspected inventory.

## Concrete source boundaries

All paths start at `apps/ios/`.

| Boundary | Current source finding | Root-owned next change |
| --- | --- | --- |
| `WaniKani/AppFlow/RootAppRuntime.swift`, named `.criticalItems` mapping; `AppContainer.swift`, `UITestDashboardFixture.makeValidatedContainer` ordinary selector/profile/admission branch | Critical maps to legacy active data, but is not among admitted ordinary active/empty/new-user accounts. `accountProjection` and `studyProfile` remain nil. | Admit only the ordinary named critical persona with its own declared seed/profile before constructor metadata writes. Keep explicit legacy scenarios, scripts and diagnostic flags separate. |
| `AppContainer.swift`, `UITestProgressRepository.fetchProgress` | Generates subject 301's statistic with 65 meaning-correct, 35 incorrect and no reading answers, yet overrides percentage to 42. Generates an extra review and changes sync freshness on the second legacy active fetch. | Read the explicit persisted shared statistic and account snapshot; read-only refresh must not create history or change full-sync time. |
| `AppContainer.swift`, `UITestSubjectStatisticsRepository.fetchReviewStatistic`, `makeSubjectDetailViewModel(subjectID:)` | Returns only subject 302's 90% statistic; subject 301 returns nil. The factory does not inject shared statistics. | Feed the same account-owned statistic source into Detail, not a second hardcoded critical special case. |
| `AppContainer.swift`, `UITestSubjectProgressRepository.fetchAssignment`, `UITestDashboardRepository.fetchDashboardProgress`, `dashboardAssignments(for:)` | Detail 301 fallback uses assignment 2301/stage 5; Progress generates assignment 20000/stage 5 for it; Today assignments are unrelated subjects 10–35 and static SRS totals. | Use the shared identity-matched assignment for Detail, Progress and Today aggregation. |
| `WaniKaniCore/FixtureSupport/HermeticFixtureAccountProjection.swift` | Codable account holds subjects, assignments, reviews, full-sync time and receipts, but no statistics. | Choose explicit persisted statistics ownership/versioning; retained review events are not lifetime-statistic input. |
| `AppContainer.swift`, `UITestFixtureAccountProjectionStore.Envelope`, `admitInitialAccount`, `load` | Storage key is `FixtureAccount.confirmedProjection.v1`; envelope contains account, review state, profile and optional seed revision. Admission checks whole-domain freshness and matching profile/revision. | Preserve legacy bytes and receipts; version the new statistics shape explicitly rather than treating a missing field as permission to seed critical values. |

`ProgressSnapshot` exposes only subject identity/type and `percentageCorrect` through `criticalItems`, not complete `ReviewStatisticData`. The test therefore compares the full Detail statistic to the declared value, then its identity/type/percentage to Progress's actual exposed projection. It does not claim to compare unavailable fields or invent an inspection-only API. Shared-source ownership must also be inspected during implementation review.

## Declared synthetic fixture, pending root approval

Preserve the current critical identity 301, vocabulary “部屋” (Room), and its 42% visible target, but replace the inconsistent sample counters with an internally consistent explicit statistic:

| Field | Declared value |
| --- | --- |
| createdAt | fixed admitted study clock minus 30 days |
| subjectID / type | 301 / vocabulary |
| meaningCorrect / meaningIncorrect | 21 / 29 |
| meaningMaxStreak / meaningCurrentStreak | 5 / 3 |
| readingCorrect / readingIncorrect | 21 / 29 |
| readingMaxStreak / readingCurrentStreak | 4 / 2 |
| percentageCorrect / hidden | 42 / false |

There are 42 correct answers out of 100; both independent answer-kind percentages are 42%. These are synthetic declared lifetime counters, **not** inferred from the 32 retained sample events. The test's literal expectation is intentionally independent of any future seed helper. If the root chooses different internally consistent counters, agree that fixture contract before implementation rather than changing expectations to fit accidental output.

Proposed assignment: identity 2301, subject 301/type vocabulary, stage 2 (Apprentice), visible and started. This preserves Detail's assignment-ID convention while making the Apprentice connection explicit. Dates and the remaining cohort must be declared by root; no official scheduling interval is inferred. The test fixes identity/type/stage and equality across readers, not an arbitrary full cohort or timestamp schedule. Retain any desired existing subject-302 90% statistic in the same shared source; do not leave it hardcoded in a different reader. Only 301 is required to appear in the critical list for this bounded seed.

## Required model-version decision

Root must decide whether statistics extend the checked account value/envelope or use a separately versioned account-owned persisted payload. Prefer one versioned account envelope so statistics restore atomically with its identity/profile; do not add a new global singleton. A distinct critical seed revision alone does not explain a changed serialized account shape for other existing personas.

Whichever representation is selected, legacy payloads without statistics must preserve their original meaning: absent is unspecified/not supplied, not a complete empty statistics history and not permission to reconstruct lifetime counters from review events. Do not rewrite old namespaces, backfill seeded 301 into them, replace receipts, or reseed after a decode failure. Fresh critical admission requires an empty namespace before metadata writes; matching version/profile/revision restores unchanged; unsupported old/mismatched/corrupt critical namespaces fail closed with their bytes retained. Existing active/empty/new-user namespaces and dedicated diagnostics must remain compatible under an explicit read policy. Root owns this choice and neighboring compatibility checks; this worker adds no model or migration.

## One actual-root contract

NEW `WaniKaniTests/FixtureIsolation/FixtureCriticalAccountCoherenceTests.swift` contains one test declaration. It constructs the ordinary `.criticalItems` root with a fresh UUID namespace, injected production-root trap and deny-all selectors. Through actual Today, Progress and Detail factories, it checks:

1. Shared account/profile admission exists and the fixed profile is critical/Gregorian UTC.
2. Subject 301 Detail has the exact declared statistic. Progress critical membership is exactly 301 and exposes the same vocabulary identity and 42%.
3. Assignment 2301/type vocabulary/stage 2 agrees among Progress, Detail and the admitted Today assignment input. Today's five SRS-category totals match Progress's shared assignment-derived categories.
4. Read-only Today/Progress refresh plus Detail statistics/progress retry changes no account, statistic, Progress snapshot, Today progress snapshot or full-sync freshness.
5. Same-namespace root reconstruction via the existing relaunch helper restores those values unchanged. This is in-process root reconstruction, not an OS process relaunch or manual proof.
6. No account-mutating records or external requests are recorded. Root production construction is a trap, and the existing fixture process guards remain active. No deliberately attempted network request is necessary.

`#expect` is used for missing admission/statistics so independent legacy-reader comparisons remain reachable; loaded snapshots use `#require` as prerequisites. Source predicts failure from nil admission/Detail statistic, inconsistent assignments/categories, and refresh-created history/freshness. **No executed failure is claimed.**

Root owns target/strict-fixture scheme registration and the exclusive test lane; no project or SwiftPM manifest is edited here. Execute the focused test before the implementation, preserve complete output, then repair only the agreed shared seed/statistics readers and rerun. No broad persona matrix or static-label tests are proposed.

After implementation, root/QA must compare read-only official critical/subject-statistics surfaces in Helium and manually navigate Today → Progress critical item → Room Detail, refresh and relaunch in Light/Default, Dark/Default, Accessibility Medium and representative VoiceOver. Use only the hermetic account; never perform a live lesson/review/account mutation. Full website critical semantics and complete lifetime statistics remain outside the proof provided by this synthetic fixture.

## Technical Analysis

- **Problem:** Critical persona readers currently disagree on identity, accuracy counters, assignment and refresh history, while the shared account has no persisted statistics contract.
- **Prepared response:** One actual-root coherence test and explicit seed/version criteria. Root owns implementation and execution; this commit changes no runtime, shared data, existing fixture namespace or parity verdict.

## Design addendum: optional versioned statistics and confirmation boundary

October 7, 2026, still source-only against `784e61d3`. Root approved the proposed initial 301 counters/streaks above as synthetic data. Root's tentative storage direction is an optional, typed, independently versioned statistics snapshot inside the existing fixture envelope. This addendum recommends boundaries; it does not finalize an API, change the prepared test, or implement the design.

### Initial admission and reads

Keep `UITestFixtureAccountProjectionStore.Envelope.account`, `reviewStateData`, `studyProfile`, `seedRevision`, and storage key `FixtureAccount.confirmedProjection.v1`. Add an optional statistics payload with its own format version and identity-keyed `ReviewStatisticData` values, rather than changing the shared Core account's existing Codable shape solely for this persona. Exact type/field names remain root-owned. Scope the requirement to the newly admitted ordinary critical profile and its declared seed revision; `nil` for old/noncritical namespaces means statistics were not supplied, not a complete empty lifetime history.

Validation must run in **both** `admitInitialAccount` branches before the first `defaults.set` or return to metadata-writing constructors, and in `load()` before any reader or write can consume an envelope. For a fresh critical namespace, validate the approved seed/payload before encoding. For restoration, require supported payload version, critical profile/revision and valid current statistics; missing/mismatched/corrupt critical payload fails closed without writing. Restored values need structural/identity validation, not perpetual equality to the initial 42% counters—later confirmed results may legitimately evolve them.

Check duplicate statistic identities, subject existence/type consistency, assignment identity for the declared critical item, nonnegative counters/streaks, current streak not exceeding maximum, and internally consistent percentage using a declared rounding rule. The initial 301 record must be visible vocabulary with the approved values. If 302's existing 90% statistic is retained, validate and store it in this same payload. Unknown payload versions must not be silently ignored. Do not infer absent records or counters from `account.reviews`.

Preserve existing old namespaces: decode an absent optional payload as absent; read/restoration must not save, backfill or transform their bytes. Existing legitimate `saveReviewStateData` / lesson / review writes must retain absence rather than manufacture statistics. An unsupported critical namespace must remain preserved and require a fresh namespace, not reuse `load()`'s legacy lazy-seed fallback. Existing receipts and study profile remain authoritative. A new critical seed revision and payload format version serve different purposes; neither replaces the other.

Provide one checked account-owned store read used by `UITestProgressRepository.fetchProgress` and `UITestSubjectStatisticsRepository.fetchReviewStatistic`, wired through `makeProgressOverviewViewModel` and `makeSubjectDetailViewModel`. For Progress, return account and statistics from **one loaded envelope** in one actor operation: two separately awaited reads could straddle a confirmed mutation. Do not fall back to generated 42% or hardcoded 302 after a checked read fails. Existing factories for other personas/explicit diagnostics may keep their declared legacy behavior; newly admitted critical readers must not. `snapshot()`/all mutators continue to validate required critical state through `load()`.

### Initial statistic is not a mutation result

The prepared read contract certifies only initial data, refresh and reconstruction. It does not authorize claiming that a completed fixture Review updates lifetime statistics. `UITestReviewSessionRepository.reviewResponse` currently supplies a `Review`, and `ReviewMutationAcceptedResult` contains that accepted review and optional updated assignment, not a lifetime-statistics response. Incorrect-answer totals and the retained event list do not establish official lifetime streak transitions. Root must separately declare a deterministic synthetic post-review statistic or explicit synthetic update rule, tied to the frozen accepted payload and known subject question shape. That declaration must be labeled fixture behavior, not inferred official API behavior.

The only eligible publication point is `UITestReviewSessionRepository.finalizeAcceptedReviewMutation` → `UITestFixtureAccountProjectionStore.finalizeConfirmedReview`. The session finalizer already checks the durable accepted journal/coherent payload, builds the confirmed assignment, and calls `persistenceStore.prepareWrite` before the store publishes. The store then calls `account.publishConfirmedAssignment`, sets cleaned `reviewStateData`, and performs one `save(envelope)`. A future supported statistics result must join **that same local envelope save** with assignment/history/journal changes. `publishConfirmedLesson` and `saveReviewStateData` alone must preserve statistics unchanged.

Do not update statistics at `persistAcceptedSubmission`, the synthetic server-acceptance ledger, an `.acceptedResponseLost` recorder event, prepared/retryable/unknown phases, an accepted marker before local finalization, or read-only refresh. Local write failure must leave the previous statistic/account/journal consistently recoverable. The existing account publication checks `appliedReviewReceipts` and treats exact replay as a no-op; it currently returns `Void`. Before adding statistics updates, root must expose or otherwise use that checked receipt authority to distinguish a newly applied event from replay. Incrementing on every finalizer call, replacing a later statistic during stale replay, or treating retained history alone as a receipt would break current safety guarantees. No second loosely coupled statistics ledger is proposed.

Until that result/receipt boundary is implemented and exercised, the critical persona may prove initial/read-only coherence only. If a critical-account review is exposed without a supported statistics result, root must explicitly surface the fixture limitation or withhold the unsupported operation; silently keeping stale “current” statistics is not completed mutation parity. Do not retroactively change old diagnostic namespaces to cover this gap.

### Focused checks required later

1. Run the already prepared actual-root read contract before implementation and after the bounded repair; it checks observable statistics/assignment agreement without private-storage tests.
2. Extend the existing admission/compatibility seam with the meaningful version boundary: a legacy payload restores without statistics/backfill; fresh supported critical admission works; missing/unsupported/mismatched critical payload refuses before metadata writes with the complete preexisting domain unchanged. Reuse the current admission fixture strategy, not a broad decoder/property suite.
3. Only when review-result publication is implemented, add one focused confirmation/recovery contract: declared accepted result updates the shared statistic once with assignment/history/journal; injected finalization failure preserves the old values; recovery/reconstruction and exact/stale replay cannot double-count or roll back later statistics; an unknown response does not publish. Reuse existing finalization/receipt fixtures and neighboring `HermeticFixtureAccountProjectionTests` rather than testing every counter combination.

Root owns all affected product methods, envelope fields, optional payload type, validation, test registration and execution. This addendum changes only this plan. No API, fixture namespace, source test, runtime, website or Simulator state was changed or exercised.
