# Routed fixture study-clock contract

Date: 2026-10-06. Branch base: `185aa487`, following the separate active-account
contracts in `b955c996`. Source plan fully inspected:
`cfb832a9`, `docs/acceptance/fixture-clock-coherence-2026-10-06/plan.md`.

Status: one parameterized Swift Testing contract, two cases, **UNEXECUTED**.
Expected-red intent is the real factory's wall-clock study timestamp; no failing
result has yet been recorded. Root owns that execution and all implementation.

## Acceptance criteria

`highWorkloadStudyFactoriesShareAccountClock(kind:)` uses a fresh guarded
`highWorkload` namespace for each of `lesson` and `review`, with no selector or
clock override. It reads the expected timestamp from `container.clock.date` and
day boundaries from `ProgressOverviewViewModel.heatMapViewModel.calendar`.

- The Lesson case calls the actual root Lesson factory, loads the picker,
  selects assignment 10000, starts that one lesson and its quiz, answers subject
  8000 using its supplied meaning, and advances after correct feedback. The
  published assignment must have the exact account timestamp and stage 1.
  Today's Lesson activity rises once; Days Studied stays 2 and full-sync
  freshness stays unchanged. Availability becomes 79 lessons /200 due reviews.
- The Review case calls the actual root Review factory, answers the first
  radical (subject 1000), checks the graded attempt timestamp, then calls `next`
  to submit/finalize. The attempt retains the exact account timestamp and stage
  3. Accepted activity belongs to the account day: Today Reviews Completed
  18 ->19, previous day stays 14, all-time total 32 ->33, due reviews 200 ->199.
  Days Studied and full-sync freshness do not change.
- Both cases reconstruct the root in the same namespace using the existing
  process-relaunch seam. Read-only refresh preserves assignments, activity,
  periods, date/calendar and freshness. Actual study factories restore without
  reintroducing the completed subject or submitting again; the restored Review
  attempt retains its timestamp. Today retains the accepted counts.
- Existing production-constructor trapping and deny-all request recording remain
  in force. Each journey records exactly one successful local study submission;
  reconstruction records none and neither root records external requests.

The test uses only existing public factory/ViewModel interfaces and observable
Progress/Today fields. Exact Review timestamp assertions use the public attempt
record; accepted persistence is checked through the resulting activity/stage and
restoration, not private journal payload keys. No new `studyNow` API is referenced.

## Limits and evidence

Only static source/diff checks are available from this worker. No Xcode, test,
Simulator, browser, system-clock change, outbound request, live-account operation,
or push was performed. The two earlier active-account contracts are unchanged.

This is not a retry-clock matrix, time-zone migration test, active-account clock
test, daily-allowance boundary test, Extra Study window audit, or manual parity
evidence. Those remain separately scoped requirements in the source plan. Root
must preserve expected-red output, check the injected timestamp boundary, run
meaningful operational-clock neighbors, and repeat the committed-product manual
journey before claiming the clock defect resolved.

## Technical Analysis

Prior repository tests supplied fixed timestamps and could miss root ViewModels
using wall time. This contract drives the real factories and checks the accepted
result against the existing account clock, including day grouping and relaunch.
It adds no production behavior and does not replace manual verification.
