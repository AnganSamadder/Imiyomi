# Permanent Review load refusal

Prepared from root `5fb6c81e` on `fix/review-permanent-refusal-20261008`.
The first test unit was executed by root as reported below; the correction is
uncompiled and unexecuted. No GREEN, manual result, accepted state or parity
credit is claimed by this worker.
Root owns registration, execution and the Simulator/browser lane.

## Scope and source trace

Inventory `REVIEW-029` is “Review queue failure and retry”: explain queue-fetch
failure and allow safe retry. This repair supports the critical-persona boundaries
`TODAY-011`, `PROGRESS-006` and `SUBJECT-037`. `REVIEW-028` loading and
`REVIEW-030` rate limiting are neighboring controls, not new acceptance claims.
`REVIEW-024` submission retry and `REVIEW-040` reconciliation remain unchanged.

Root reported an enabled Retry repeating the explicit initial-statistics-only
reason during manual observation at `e978`. This worker did not perform or claim
that observation. Source inspection shows `performLoad`'s generic catch turns
the typed `StudySessionUnavailableError` into `failed(localizedDescription)`.
`retryLoad` guards only a 429 deadline. The View's failed-load card uses the same
retry helper as submission/reconciliation; a global helper restriction would
change unrelated actions.

The Core protocol already supplies optional `unavailableReason`: non-nil denotes
a supported restriction that retrying the same session cannot remove; nil retains
unrelated error behavior. Classification must use this contract, not string
matching, localized descriptions or a persisted-format change.

## Executable-before-fix expectations

The existing critical refusal contract now calls programmatic `retryLoad` and
checks the same failure/account/envelope/opaque recovery/domain afterward.
Existing refusal and mutation-prevention expectations remain intact.

The new actor spy test counts real queue calls. A permanent typed error uses a safe
reason deliberately different from its localized error text. Initial load must
present that reason; programmatic retry must not issue a second queue request or
write the retained session. Explicit fresh loads exercise cancellation and later
success without carrying the old restriction. Parameterized offline and
protocol-conforming nil-reason errors retain ordinary successful retry.
These expectations compile against existing APIs; no new eligibility API is
required by the before-fix test unit. No sleeps, network or private product hook.

Selectors:

```text
WaniKaniIntegrationTests/FixtureCriticalStudyRefusalTests/criticalStudyRefusesBeforeAcceptanceAndPublication()
WaniKaniIntegrationTests/ReviewSessionLoadRefusalTests/test_retryLoad_whenPermanentlyUnavailable_preservesRecoveryWithoutAnotherQueueRequest()
WaniKaniIntegrationTests/ReviewSessionLoadRefusalTests/test_retryLoad_whenTransientOrUnrelatedUnavailableError_retriesQueue(unrelatedUnavailableError:)
WaniKaniIntegrationTests/ReviewSessionLoadRefusalTests/test_retryLoad_whenRateLimited_waitsForDeadlineThenLoadsEmptyQueue()
```

Root can also replay unchanged `ReviewSessionViewModelTests` methods
`test_retryLoad_whenRateLimited_blocksUntilServerWindowExpires()` and
`test_load_whenCancelled_doesNotPublishRetryOrEraseDurableSession()` through their
existing target. No new passing execution is asserted for those controls.

## Initial baseline and control correction

Root reported the initial baseline exited 65 at October 8, 2026,
01:33:26.323 UTC (testing duration 30.206 seconds). It read the complete log,
summary and tree: three methods/four executions. The source worker also read
the complete [retained packet](executed-red/README.md) at root `6219066a`.
The critical fixture contract
passed. The permanent spy failed five assertions: safe reason twice, queue count
after Retry, and subsequent counts offset by that extra request. Those are
product failures; no passing-after result is claimed.

Both transient arguments failed only the invented `sessionSaveCount == 1`
expectation. Their successful Retry state and queue-count assertions did not fail.
Source diagnosis: the empty-queue branch calls `persistVisibleSession`, which
selects `.clear` for `.empty` and invokes `clearReviewSession`. The first spy
omitted that override, so the protocol default threw `journalUnsupported` and
the ViewModel retained a persistence notice. A successful empty queue must clear
its local snapshot, not save an empty one.

The corrective test-only unit adds the supported clear operation/count to the
spy. It requires one clear, zero saves, a nil stored session and no persistence
notice for transient success. Permanent refusal/retry/cancellation now also
requires zero clears alongside the original exact recovery/zero-save checks.
The original successful Retry after cancellation restores the saved empty
snapshot with zero clears/saves. One additional `load(restoreSavedSession: false)`
exercises fresh empty-queue clearing: request 4, one clear, nil stored state and
zero saves. The original
five safe-reason/request-count expectations are retained. One compact fixed-clock
429 control checks no queue request before the saved deadline and successful
request 2/empty clearing at the deadline; it uses no sleep or wall-clock advance.
The original test-only commit and raw initial RED remain unchanged. Product
persistence is not modified to fit an incorrect expectation. Root owns replay.

## Limits

Static diff checks are the only worker validation. Root's initial baseline
separates five product failures from two control-harness failures. The corrected
unit requires replay; no passing-after claim follows from source inspection.
It does not certify production repository behavior, live
study mutation, manual control state, appearance, Dynamic Type, VoiceOver,
interruption persistence or complete critical-persona parity.

## Technical Analysis

- Problem: the load catch loses a permanent typed restriction, leaving enabled
  Retry to repeat an operation that cannot remove it.
- Solution: prepare request-count, state/recovery-preservation and transient
  controls first, then retain the typed reason and guard only load Retry.
