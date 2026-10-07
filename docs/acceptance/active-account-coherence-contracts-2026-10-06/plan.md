# Ordinary active-account coherence contracts

Date: 2026-10-06. Base: `185aa487`. Status: two expected-red Swift Testing
contracts written, **UNEXECUTED**. No build, test, website observation, Simulator
interaction, or parity verification is claimed here.

Sources inspected:

- `docs/acceptance/active-account-projection-2026-10-06/plan.md`, introduced in
  `f4a992`: identity audit, canonical seed, reader publication, and selector scope.
- `bbbcae9d`: future-subject catalog and decision addendum. This separate commit
  was not integrated into this test branch and its tests were unexecuted when
  inspected. These contracts do not depend on its new helper symbol.

## Acceptance criteria

Only the ordinary authenticated `activeMidLevel` root is in scope. No dedicated
content, fault, lifecycle, or diagnostic selector is enabled.

1. Progress holds exactly 29 distinct assignment pairs: `10...35` map to the
   same-numbered subject, and `42/100`, `43/101`, `44/102` are unstarted stage-0
   lessons. The 51-subject union contains all 29 assigned subjects and the 22
   declared reference-only subjects; reference content receives no assignment.
2. Due Reviews has the twelve exact pairs `10...21`; stages are 2 for `10...13`
   and 5 for `14...21`. Future `22...35` are deliberately typed as radicals;
   every declared stage and availability offset from the source plan survives.
   The Lesson queue is exactly `42/100`, `43/101`, `44/102` in that order.
3. Actual root Progress, Today, Catalog and every assigned Subject Detail agree
   on identities, assignment type/state and canonical freshness. Account level
   is explicitly 4, not the maximum catalog level 15. Initial SRS totals are
   Apprentice/Guru/Master/Enlightened/Burned `10/12/3/1/0`. Today shows three
   available lessons and twelve due reviews. A read-only refresh preserves
   assignments, history and full-sync timestamp (`fixture now - 300 seconds`).
4. Confirm Lesson assignment 42 at the supplied fixture timestamp and finalize
   Review assignment 10 through prepare/submit/finalize. Actual Detail readers
   show subject 100 at stage 1 with that exact start timestamp and subject 10 at
   stage 3 with its original start timestamp. Unknown next availability stays
   nil; neither route invents a passed date. Catalog marks both `.inReviews`.
5. The shared readers then show two lessons, eleven due reviews, and SRS totals
   `11/12/3/1/0`. One Lesson and one Review activity event are added. All fourteen
   original future assignments and the full-sync date remain unchanged. Refresh,
   same-namespace reconstruction and replay retain those values without another
   succeeded submission or duplicated activity.
6. Both journeys use the existing public-root fixture helper whose production
   constructor traps. Unique namespaces are disposed only at test teardown.
   Same-namespace reconstruction uses the existing process-relaunch seam. No
   external request may be recorded; the seed journey records no mutations.

## Tests and evidence status

Both contracts are in
`apps/ios/WaniKaniTests/FixtureIsolation/RootFactoryScenarioIsolationTests.swift`:

- `activeAccountReadersShareCanonicalSeedAndFreshness`
- `activeAccountConfirmedStudyTransitionsShareReadersAndRestoration`

They use observable root ViewModels and public fixture repository methods, not
private persistence keys or UI-label assertions. Static diff review is the only
validation performed by this worker. Root must record the expected-red result,
integrate the seed/readers, run the focused checks, and obtain separate manual
Simulator and website-comparison evidence. The QA execution lane was not used.

## Limits and remaining work

Future radicals `22...35` are explicitly local numeric fixture subjects, with no
official URLs, readings, audio or relationships. They do not verify official
content or an SRS scheduling interval. Existing due content aliases retain their
template levels, including level-15 subjects 20 and 21, and omit relationship IDs;
they do not prove official unlock behavior or a complete official subject graph.
Original reference content retains its separately declared relationships.

The account-level assertions cover Today/Progress projection only. Fixture token
validation does not supply a user/level record; authentication or header account
metadata must be audited separately, without consulting a real token. External
content links and their semantics also need their own manual audit.

These two contracts do not extend response-loss/finalization-failure coverage to
the ordinary active account, alter dedicated probes, unify Extra Study's generated
inputs, or prove platform-wide coherence. Existing high-workload recovery tests
are separate evidence, not proof for this seed. Browser comparison, appearance,
Dynamic Type, accessibility and manual navigation remain unverified here. No
live-account operation or push was performed.

## Technical Analysis

The demonstrated defect is disconnected ordinary-account identities and state
across study, Progress and subject readers. The tests require one declared seed
and confirmed publication through the actual root factories, then check the same
observable state after reconstruction and replay. Root owns all production
implementation, shared infrastructure, project registration and execution.
