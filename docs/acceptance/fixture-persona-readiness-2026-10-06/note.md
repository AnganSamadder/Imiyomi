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

## Proposed returning-account seed and admission

Source-only proposal, October 6, 2026, checked against canonical `b94a3eb4`.
Contract `44eb2f06` remains unintegrated and unexecuted pending the QA lane.
No implementation, additional tests or project changes accompany this proposal.

Define ordinary `.emptyQueues` as a returning level-4 account with no currently
available Lessons or Reviews at the admitted study time. Retain a populated
catalog, SRS assignments, review history and scheduled future work. A concrete
small seed can reuse the canonical active account's validated subject identities
and 26 started assignments, preserving their stages and 32 identity-linked
historical Reviews. Give the formerly due twelve assignments a declared future
availability, for example study time plus two hours, and preserve the other
fourteen assignments' existing future dates. These are synthetic seed dates,
not a simulated submission or a claimed official scheduling rule.

Do not carry the active account's three unlocked lesson assignments into this
seed. Their subjects may remain in the catalog as explicitly locked, with no
assignment. Normalize any other unassigned catalog examples to an explicit
locked state too; old browser-only Burned/Review labels must not masquerade as
account state. `SubjectCatalogState.init(assignment:)` at
`Models/SubjectSnapshot.swift:10` maps any visible unstarted assignment to
`.inLessons`, even without `unlockedAt`; `isAvailableForLesson` at line 219 also
requires an unlock date. Thus a stage-zero placeholder with nil unlock date is
not a sound way to represent locked content across these readers. Keep locked
subjects unassigned for this bounded seed. Do not add future Lesson unlocks or
invent completed Lessons merely to make the queue empty.

Construct one validated `HermeticFixtureAccountProjection` before building the
ordinary persona's readers. Derive Summary Review groups and `nextReviewsAt`
from the same visible, started, non-Burned stage-1...8 assignments used by
`AssignmentReviewForecast`, using their exact availability dates. Only dates
at or before the fixed study time enter the current Review queue. Summary
Lessons and the Lesson picker must both have no eligible assignment. Derive
Progress, catalog/detail states, activity and freshness from the projection;
remove the ordinary account's forced empty Progress result, not the diagnostic
path. Read-only refresh must not append the legacy generated Review event.
Admit the existing read-only Extra Study adapter with this same projection and
study profile. Recent Lessons and recent mistakes can remain nonempty even
when both current study queues are empty; Burned eligibility follows actual
stage-nine assignments, not catalog examples. No count-only override is enough.

The relevant current boundaries are `AppContainer.swift:1569` for Summary,
`1600` for assignment reads, `3845,3972` for Progress's early empty return,
`2577` for shared Extra Study, and `8037,8364` for selector/profile admission.
The current Summary reader validates the projection but still uses separately
seeded groups. Sharing a store alone therefore does not establish agreement.

Admit only the ordinary `.emptyQueues` selector combination under the existing
ordinary-selector guard. Leave explicit legacy scenarios, scripts, diagnostic
flags and all other personas on their existing paths. Persist a distinct seed
revision together with the profile's account kind, fixed study date, Gregorian
UTC calendar and time zone. Use the existing fixture anchor at
`AppContainer.swift:7956`, not wall time, including after reconstruction.
Do not reuse the clock schema version as an implicit account-seed revision.

Old namespaces must not silently acquire this new account meaning. The current
store at `AppContainer.swift:5587` checks selected Lesson/Review keys and profile
equality, but absence of its envelope does not prove a fresh namespace. Root
should distinguish a genuinely fresh namespace before factories write metadata,
admit the new revision there, and restore only a matching admitted revision.
Leave older diagnostic namespaces on their preserved path; where old/new
admission cannot be resolved safely, report a preserved-fixture blocker and
require a new namespace without clearing or rewriting the old data. Do not
import accepted-server ledgers as confirmed history. An intact embedded Extra
Study practice cursor is compatible local practice, not corruption; preserving
it must not replace its saved queue with new eligibility or mutate account data.

At most three follow-up checks are warranted beyond the existing zero-due test:

1. Through actual root readers, the declared future assignment identities/dates
   produce matching Summary groups, next-review timing and five-day forecast;
   Lesson availability stays zero while locked subjects remain locked.
2. Progress, catalog/detail and Extra Study agree with the same nonempty returning
   account's assignment stages/history and explicit level. Refresh/reconstruction
   preserves history and full-sync freshness, without creating activity or account
   mutations. Ordinary local reader metadata writes are outside that assertion.
3. A matching admitted revision restores unchanged; a preserved old or mismatched
   namespace cannot be silently reseeded. Diagnostic selectors retain their old
   behavior, and protected practice/recovery data remains intact.

These are acceptance proposals, not new tests or proof of parity. Root owns the
seed, compatibility decision, reader changes and execution scheduling.
