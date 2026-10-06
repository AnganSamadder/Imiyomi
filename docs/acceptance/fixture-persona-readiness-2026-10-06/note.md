# Remaining persona readiness: source checkpoint

October 6, 2026. Canonical source inspected: `5b5f64b8`, including Extra Study
adapter integration `be1c1ea5`. This is static/source evidence only. No test,
build, Simulator, Computer Use, network, credential or persistence access was
performed. No source/project/inventory changes or parity verdicts are proposed.

## Admission and reader boundary

`RootAppRuntime.swift:913–968` declares `.newUser`, `.emptyQueues`,
`.burnedSubjects` and `.criticalItems`. `newFreeUser` is the legacy UITest scenario
to which `.newUser` maps; the other three map to legacy `.activeMidLevel`.
These names select fixture content, not automatic admission to a coherent account.

`AppContainer.swift:8037–8046,8356–8394` admits the shared account projection only
for ordinary active-mid-level and eligible high-workload composition. The fixed
study profile is narrower still. All four personas examined here have nil
`accountProjection` and nil `studyProfile` on their plain named fixture path.
This does not bypass fixture isolation; it means their user-visible readers still
use separate diagnostic data instead of one confirmed account model.

The new Extra Study factory (`2577–2599`) requires **both** a projection and a
study profile before calling `HermeticExtraStudyEligibility`. Both Today and
Extra Study use that factory, but none of these four personas satisfies its gate.
The fallback (`3655–3678`) remains a browser-prefix Recent Lessons/Mistakes queue
plus catalog-marked Burned subjects for the burned persona.

| Persona | Actual source behavior | Readiness limit |
| --- | --- | --- |
| `.newUser` / legacy `.newFreeUser` | Summary, assignment, Lesson, Review and browser seeds are empty (`8831–8834,8880–8882,9610–9612,9675,10193–10196`). Progress explicitly returns level 1, no subjects/assignments/history and nil freshness (`3972–3986`). Extra Study is empty because its browser input is empty. | Useful isolated no-work/new-user state, not a shared account lifecycle. Today's static 18 radical/18 kanji targets (`10229–10237`) do not come from that empty catalog. It cannot yet prove first-lesson availability or accepted-start propagation. |
| `.emptyQueues` | Override clears Summary, Review fixture and Lesson queue only (`8073–8076`); active assignments and 18 browser subjects remain. Progress forcibly returns no subjects/assignments/history (`3972–3986`); Today uses legacy level-4/SRS/activity values; Extra Study falls back to subject 301 in both recent modes. | Queue emptiness is inconsistent with retained due assignments and separately empty Progress. This is not a coherent returning-account persona. |
| `.burnedSubjects` | Active legacy Summary/assignments/Lessons/Reviews and browser catalog remain. Extra Burned membership filters browser `catalogState == .burned`; Subject Detail adds the dedicated resurrection repository (`2716–2723`). Progress generates its own assignment IDs/stage cycle (`3866–3895`). | A useful Burned/resurrection diagnostic, not shared Burned account state. For example catalog subject 302 is Burned (`8938`), while its fallback Detail assignment is stage 5 (`5266–5291`). Do not promote a populated Extra list into SRS/account parity evidence. |
| `.criticalItems` | Active legacy inputs remain; Progress assigns the first browser subject a 42-percent statistic (`3945–3950`). Detail statistics are separately hardcoded only for subject 302 (`5297–5313`), while the first browser subject is 301. | A critical-list diagnostic. Item identity, statistics and detail do not yet establish one review-history-backed account. Refresh also uses the legacy generated-history/freshness path (`3905–3906,3965–3966`). |

## One next meaningful boundary: empty due work

The concrete mismatch is within `.emptyQueues`, not a speculative persona matrix.
`fetchDashboardSummary` returns the overridden empty Summary, and the actual
Review repository has no queue. But `fetchDashboardAssignments` falls back to
the retained 26 active assignments (`1600–1605`): twelve due `10...21` and fourteen
future `22...35`. `DashboardHomeViewModel.fetch` separately creates the Summary
forecast and assignment forecast (`743–759`) and publishes both (`775`). Thus
source predicts zero Summary-ready Reviews alongside twelve assignment-ready
Reviews. Runtime reproduction is still required.

Recommend one actual-root contract for a fresh `.emptyQueues` namespace: load
Today and the Review queue; require the Summary-ready count, assignment forecast
`availableNowCount`, and queue count to agree at zero; repeat after read-only
refresh/reconstruction with no mutation/outbound record. This answers an exact
user-visible inconsistency and can fail with current public APIs. Do not yet add
a wider parameterized suite or change shared admission.

Before extending this into a full persona, declare whether it represents a
returning account with no **currently due** work (future Reviews/history may
remain) or a wholly empty account. Empty queues alone do not imply no SRS history,
no Burned subjects, or no Extra Study eligibility. Preserve dedicated probes and
old namespaces; no retrospective seed rewrite is warranted.

## Inventory prerequisites and evidence limits

The canonical inventory is explicitly a historical-checkpoint registry, not a
current runtime pass. Relevant prerequisites are AUTH-012/TODAY-013/PROGRESS-010
for new users; TODAY-005/007/008, LESSON-024, REVIEW-019, PROGRESS-009 and EXTRA-005
for empty states; EXTRA-003 and SUBJECT-035 for Burned/resurrection; TODAY-011 and
PROGRESS-006 for critical items. The new-user/empty Progress rows still lack an
authenticated rendered state; existing public guidance is not a manufactured
owner state. Each persona needs its corresponding safe website observation and
manual fixture walkthrough before parity credit.

Existing `progressEmptyStatesDoNotInventSubjectsOrReviews` checks only the empty
Progress projection. It does not compare Today, assignment forecasts, queues or
Extra Study, so its presence does not close the concrete mismatch above. No
execution result is newly attributed to that test here. Recent adapter evidence
for active/high-workload accounts must not be transferred to these four personas.

## Technical Analysis

The fixture platform has coherent readers for explicitly admitted accounts, but
the remaining named personas still compose legacy diagnostic slices. The next
bounded check should expose `.emptyQueues` due-work disagreement through the real
root, then guide a narrowly declared account seed. Root retains ownership of
admission, persistence, AppContainer, project registration and implementation.

## Follow-up: zero-due contract authored, unexecuted

`FixtureEmptyQueuesAgreementTests.emptyQueuesRetainZeroDueAgreementAcrossRootReaders`
now exercises the real named root, Summary due IDs, Today Summary/assignment
forecasts, fixture Review repository and routed Reviews ViewModel. It repeats
load/refresh and same-namespace reconstruction with production-construction traps,
deny-all checks and no Lesson/Review mutation records. It makes no assertions about
future work, history or level. Intended baseline failure is assignment due count
12 versus Summary/Reviews zero; no red execution result is claimed yet.

Root must register the new
`WaniKaniTests/FixtureIsolation/FixtureEmptyQueuesAgreementTests.swift` in the
integration target and selected strict-fixture scheme before scheduling it.
No shared source or project changes accompany this contract. Tests, Xcode and
manual UI work remain unexecuted by this worker.
