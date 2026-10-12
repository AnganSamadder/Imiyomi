# Canonical Review queue-start rate limit

Date: 2026-10-08. Source base: `76351a64`. Branch:
`test/canonical-review-queue-rate-limit-20261008`.
Status: source-only TESTPREP, blocked on a root-owned clock seam. No test file,
execution, RED, GREEN, manual observation or acceptance is claimed.

Scope is REVIEW-029/030: queue-start 429, safe retry and same-namespace
reconstruction. Final Review POST cooldown, accepted-response recovery, Last
Answers replay and live rate limiting are separate boundaries.

## Exact selector and source findings

Use the existing ordinary raw selector, not a new flag or legacy probe:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario rateLimited
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=<test-owned UUID namespace>
```

Require resolved deny-all and a trapping `makeProductionRuntime` closure in
`RootAppRuntime.make`. Reconstruct through `prepareFixtureProcessRelaunch` with
the same namespace; dispose only that owned namespace at teardown. No credential,
account, network or fixture-storage operation was executed during this research.

- `RootAppRuntime.swift:960` maps `rateLimited` to legacy `reviewRateLimited`.
  `AppContainer.swift:8335` excludes it from canonical active-seed admission;
  `:8537` consequently supplies no ordinary study profile. This is a current
  source-predicted admission gap, not an executed failure.
- `AppContainer.swift:8429` configures one queue failure with
  `NetworkError.rateLimited(retryAfter: 3)` and zero start delay. It does not
  configure final submission failure. `startReviewSession` at `:6139` consumes
  the failure through `UITestReviewStartState` (`:5509`), an in-memory actor.
  A fresh fixture/root constructs a new actor, so reconstruction after expiry
  can re-arm the failure. No durable queue-failure consumption contract exists
  on that path.
- The actual fixture factory `makeReviewsViewModel` at `:2260` hardcodes
  `now = { Date() }`. Its `clock.date`/`fixtureStudyNow` is the separate fixed
  study timestamp, not a controllable retry clock. `RootAppRuntime.make` at
  `:1781` exposes no clock injection. The repository's existing `now:` argument
  cannot control the ViewModel deadline or `retryLoad()` eligibility.
- `ReviewSessionViewModel.swift:785` restores a durable absolute deadline before
  queue access; `:1912` calculates it from its private `now()` plus three seconds.
  `canRetryLoad(at:)` (`:599`) only queries eligibility; `retryLoad()` (`:604`)
  uses private `now()`. Passing an artificial date to the query does not advance
  the actual-root action. Constructing a separate ViewModel directly would bypass
  the factory this journey must prove.

## Proposed observable acceptance criteria

One eventual `@MainActor` Swift Testing method should cover this journey:

1. Before queue load, require admitted profile `accountKind == "rateLimited"`,
   Gregorian/GMT study date `1736956800` (2025-01-15 16:00 UTC), explicit level 4,
   51 subjects, 29 assignments, 32 historical reviews and freshness `studyDate -
   300`. Due assignment/subject pairs are exactly `10...21`, stages 2 for
   `10...13` and 5 for `14...21`; Today remains three lessons/twelve reviews and
   Progress SRS totals remain `10/12/3/1/0`. Declare these facts independently,
   following the existing active-account contract; do not recompute its filters.
2. With an injected operational clock at `T`, ordinary root Review load reports
   the queue-start 429 and saves the absolute deadline `T + 3`. No answer,
   pending Review mutation, accepted submission or new Review history exists.
   Account projection and freshness remain byte/value-equivalent to the initial
   read. Only genuine local recovery persistence is permitted; no journal seed.
3. Retry at `T` and `T + 2` does not issue another queue request. Same-namespace
   reconstruction at `T + 2` retains exactly `T + 3`, rather than resetting the
   window or issuing a queue request. This requires observable actual-root queue
   attempts, not just a countdown-label assertion.
4. Advance that same operational clock to `T + 3`; one actual-root Retry loads
   exactly the twelve due pairs without a second 429. Clear the cooldown marker
   using normal recovery behavior, with no Review POST or account mutation.
   Further reconstruction/read refresh retains the same eligible queue, Today,
   Progress, history and freshness. All roots record no external requests or
   production dependency construction.

No answer has been entered at this cold-start boundary. This does not claim
REVIEW-030's broader retention of partially answered progress.

## Smallest next preparation and preserved evidence

No new test is added: the full factory journey cannot be deterministic with the
existing public seams without sleeps, direct ViewModel replacement or invented
API. TDD therefore stops before implementation or a misleading admission-only
test. Root should first authorize a narrowly fixture-scoped operational-clock
injection through its actual Review factory (default behavior unchanged), and
identify a public observable queue-attempt seam. Then prepare one regression
whose first requirement is canonical admission and run its meaningful RED before
adopting `rateLimited` or durable one-shot consumption. Root owns all seams,
shared-account compatibility, registration, execution and manual lane decisions.

Reuse existing deadline/refusal controls rather than duplicate them:
`ReviewSessionLoadRefusalTests.test_retryLoad_whenRateLimited_waitsForDeadlineThenLoadsEmptyQueue`,
and `ReviewSessionViewModelTests` methods
`test_load_whenRateLimited_relaunchRestoresDeadlineBeforeQueueAccess` and
`test_load_whenRateLimited_preservesPriorQueueUntilRelaunchBoundary`. Their direct
mock-repository clocks do not establish this actual-root account journey.
The existing active-account reader contract supplies the literal seed baseline.

Preserve diagnostic workload/script selectors, unknown-selector refusal,
permanent study refusal and restored namespace integrity. Do not transform or
reseed a restored legacy namespace into a canonical account; any new profile or
revision incompatibility must refuse before writes. No migration/bypass is
authorized here. Existing branches, including `15c82dd4`, remain unchanged.

Inventory rows REVIEW-029/030 are historical partial checkpoints: official API
documentation was rendered, but no authenticated queue failure or live 429 was
induced. The current evidence index's REVIEW-029 load-refusal packets, including
mock-based 429 controls, do not accept this ordinary rate-limit account journey.
No whole-ID, visual, accessibility, official-content or production verdict changes.

## Technical Analysis

Problem: ordinary `rateLimited` still selects legacy account content; its real
root clock is not controllable and its queue failure resets on reconstruction.
Solution: record the exact bounded journey and prerequisites without introducing
a factory-bypassing test. Validation is source inspection and documentation diff
review only; runtime behavior remains unexecuted and root-owned.
