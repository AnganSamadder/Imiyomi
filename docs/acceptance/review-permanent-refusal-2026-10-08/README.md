# Permanent Review load refusal TESTPREP

Prepared from root `5fb6c81e` on `fix/review-permanent-refusal-20261008`.
This first unit changes tests and this note only. It is uncompiled and unexecuted;
no new RED, GREEN, manual result, accepted state or parity credit is claimed.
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
write the retained session. An explicit fresh load followed by cancellation and
successful Retry must clear the old restriction. Parameterized offline and
protocol-conforming nil-reason errors retain ordinary successful retry.
These expectations compile against existing APIs; no new eligibility API is
required by the before-fix test unit. No sleeps, network or private product hook.

Selectors:

```text
WaniKaniIntegrationTests/FixtureCriticalStudyRefusalTests/criticalStudyRefusesBeforeAcceptanceAndPublication()
WaniKaniIntegrationTests/ReviewSessionLoadRefusalTests/test_retryLoad_whenPermanentlyUnavailable_preservesRecoveryWithoutAnotherQueueRequest()
WaniKaniIntegrationTests/ReviewSessionLoadRefusalTests/test_retryLoad_whenTransientOrUnrelatedUnavailableError_retriesQueue(unrelatedUnavailableError:)
```

Root can also replay unchanged `ReviewSessionViewModelTests` methods
`test_retryLoad_whenRateLimited_blocksUntilServerWindowExpires()` and
`test_load_whenCancelled_doesNotPublishRetryOrEraseDurableSession()` through their
existing target. No new passing execution is asserted for those controls.

## Limits

Static diff checks only. This unit supplies a baseline-executable seam, not an
observed failure. Root must retain actual outputs before granting executed
before/after credit. It does not certify production repository behavior, live
study mutation, manual control state, appearance, Dynamic Type, VoiceOver,
interruption persistence or complete critical-persona parity.

## Technical Analysis

- Problem: the load catch loses a permanent typed restriction, leaving enabled
  Retry to repeat an operation that cannot remove it.
- Solution: prepare request-count, state/recovery-preservation and transient
  controls before a load-only classification/eligibility fix. Product is unchanged.
