# Critical statistics admission TESTPREP

Prepared from root `adcc6560` on `test/critical-statistics-admission-20261008`.
This unit adds one test file and this note only. Product source, existing tests,
storage APIs, project registration and other worktrees are unchanged. No build,
test, Simulator, browser or network action ran here; no new RED or GREEN is claimed.

## Two bounded contracts

1. A parameterized admission check removes the supported critical envelope's
   optional `reviewStatistics` payload or changes only its `formatVersion` to 2.
   `makeValidatedContainer` must throw before metadata writes. The complete
   preexisting account domain, including a sentinel, and the exact incompatible
   envelope bytes must remain unchanged; no mutation or external request is recorded.
2. An ordinary active account envelope without `reviewStatistics` reconstructs
   through the actual guarded root. Repeated store snapshot reads retain the
   complete account/profile, entire domain and exact envelope bytes. No backfill
   or mutation is allowed. Absence means unspecified/not supplied; this test does
   not interpret it as an empty lifetime-statistics history.

Each test owns a random namespace and disposes only that namespace. Root creation
uses ordinary selectors, `-UITesting`, `WANIKANI_UI_TESTING=1`, deny-all policy,
`WANIKANI_NETWORK_DENY_ALL=1` and an injected production-root trap. The rejection
call uses the existing throwing fixture constructor so it can inspect preservation
after failure rather than crash through the nonthrowing root wrapper.

## Storage and setup boundary

Root selected optional Envelope JSON key `reviewStatistics`, with typed shape
`{formatVersion: 1, records: [ReviewStatisticData]}`. Existing envelope fields,
Core account Codable representation and `FixtureAccount.confirmedProjection.v1`
remain unchanged. Ordinary critical admission requires the payload, critical
profile and seed revision 1. Noncritical active/empty/new-user absence keeps its
old meaning and bytes. This unit exercises the active representative only.

The tests reuse the JSON admission compatibility seam in
`FixturePassedCreditRevisionAdmissionTests`, not a new private product API.
Critical setup first requires actual native admission, supported payload version,
critical profile/revision and record identity 301. It then changes only the
declared payload boundary; account, applied receipts, review state, profile,
revision and payload records are otherwise preserved. Exact byte comparisons start
after this explicit JSON setup, since serialization may reorder the initial bytes.

The approved initial seed remains synthetic subject 301/assignment 2301/stage 2
with 42% counters; legacy subject 302's fabricated 90% statistic is omitted. The
new record-identity prerequisite prevents an unsupported-version case from being
an empty or unrelated payload. It does not duplicate the original fresh-critical
reader/reconstruction contract or derive lifetime counters from retained reviews.
That contract and its [critical plan](plan.md) remain unchanged.

## Selectors and execution limits

New file: `apps/ios/WaniKaniTests/FixtureIsolation/FixtureCriticalStatisticsAdmissionTests.swift`.
Intended selectors:

```text
WaniKaniIntegrationTests/FixtureCriticalStatisticsAdmissionTests/test_makeValidatedContainer_missingOrUnsupportedCriticalStatistics_refusesWithoutRewriting(unsupportedVersion:)
WaniKaniIntegrationTests/FixtureCriticalStatisticsAdmissionTests/test_activeAccount_withoutStatistics_restoresAndLoadsWithoutBackfill()
```

There are two declarations and three executions (missing, unsupported version 2,
and active compatibility). At preparation base, ordinary critical admission and
the new payload are absent. The first test may therefore stop at its admission
prerequisite; this is not newly observed failing-before evidence. Root owns
registration, compilation and execution after its actual baseline repair.

Static diff checks are the only local validation. These tests do not cover a
general migration matrix, all corrupt structures, confirmed Review statistic
publication, replay receipts, write failures, cross-runtime concurrency, manual
navigation, accessibility or live account/website behavior. They grant no whole-ID
parity credit.

## Technical Analysis

- Problem: requiring new critical statistics must not turn missing or unsupported
  preserved payloads into permission to reseed, and optional-field adoption must
  not rewrite older noncritical accounts.
- Solution: prepare focused rejection/domain-preservation and active compatibility
  contracts at existing admission/read boundaries. No implementation is changed.
