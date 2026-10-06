# Three remaining persona readers: next bounded work

October 6, 2026. **Source-only; partial.** No build, test execution, Simulator,
browser, runtime, credential, or account access. No parity credit is claimed.
Read the full prior `fixture-persona-readiness-2026-10-06/note.md`, including its
empty-account follow-ups. The repaired empty persona is not re-audited here.

## Pinned source and branches

- Integrator product: `17124a1ef33050e31eb83c206b269681ea4e602a`, on
  `fix/fixture-account-review-coherence` when inspected.
- This document: `docs/current-fixture-persona-readiness`, branched from that
  product in the existing isolated worker worktree. Earlier worker branches stay
  intact. Only this new plan is changed.
- `apps/ios/WaniKani/AppFlow/AppContainer.swift` blob:
  `419961cedb1e168caff88b5168141264c8eec22c`.
- `apps/ios/WaniKani/AppFlow/RootAppRuntime.swift` blob:
  `258233800c652f16836c612e2ebb96ddcaad1ab1`.
- `apps/ios/WaniKaniCore/FixtureSupport/HermeticFixtureAccountProjection.swift`
  blob: `d1cbe435a44e2f60901865df55f65a918ec1856d`.

All AppContainer line numbers below refer to that pinned product, not future
integrator changes. This plan is queued while root owns build/manual verification.

## Current branches that still bypass the account

`RootAppRuntime.swift:943–969` maps `newUser` to legacy `newFreeUser`; burned and
critical personas map to legacy `activeMidLevel`. AppContainer's ordinary-selector
guard at `8143–8159` admits canonical active and empty accounts only; workload has
its separate gate at `8299–8311`. Consequently all three ordinary named personas
still receive nil `studyProfile` and nil `accountProjection` (`8306–8369`). This is
reader incoherence, not evidence of a production-dependency escape.

| Persona / inventory | Remaining source-backed gap |
| --- | --- |
| `newUser`: AUTH-012, TODAY-013, PROGRESS-010 | Legacy assignments/browser subjects are empty (`8988–9032`); Review is nil (`9754–9757`); Summary is empty (`10337–10340`). Progress returns early with level 1, empty data, nil sync and `.current` calendar (`3996–4014`), bypassing even a future supplied projection unless changed. Today instead invents 18 radical/18 kanji targets (`10373–10387`). Extra Study reaches the empty browser fallback, not shared eligibility. |
| `burnedSubjects`: EXTRA-003, SUBJECT-035 | Extra filters browser `catalogState == .burned` (`3695–3707`), yielding 302, 309, 308, 316–319, 310 from the catalog. No matching account stage-nine cohort exists: dashboard assignments remain 10–35, and Progress generates different assignments/stages (`3891–3920`). Detail gives only 308 a stage-nine radical assignment 2308; every other fallback gets stage five and vocabulary type (`5323–5357`), including burned kanji 302. Resurrection supports only 2308 and writes a separate ID store, not the account projection (`5100–5137,5200–5315`). Its factory still supplies wall time (`2740–2746`). |
| `criticalItems`: TODAY-011, PROGRESS-006 | Progress marks first browser subject 301 as 42% (`3948–3974`), while Detail statistics exist only for 302 at 90% (`5362–5382`). Progress refresh generates an extra review and newer sync timestamp (`3931–3945,3989–3991`). Today uses static level/SRS/activity (`10353–10372`), not that cohort. The checked projection currently contains subjects, assignments, reviews and full-sync time, but **no review statistics**; merely admitting it would leave the split statistics intact. |

Extra's actual shared eligibility requires both projection and profile
(`2601–2616`). Subject catalog/detail assignment readers already accept the
projection (`4504–4507,5323–5328`). Dashboard progress also already accepts it
(`1644–1662`), but assignment-derived Summary grouping is currently enabled only
for empty-account composition (`2239–2241`): adding a store alone is insufficient.

## Smallest next implementation, in order

1. **New-user shared empty baseline.** Declare level 1, no assignments/history,
   nil full-sync date, and no invented level-target subjects. Feed the same checked
   snapshot and Gregorian UTC profile into Today, Progress, catalog/detail and
   Extra. Remove the ordinary new-user early-return bypass, leaving diagnostic
   selectors unchanged. Keep authentication/onboarding state separate from level
   and account data. This preserves the existing no-work persona's meaning; it
   does **not** establish a real newly registered user's initial lesson queue.
   First-lesson availability remains a separate declared seed/official-observation
   requirement, not something to fabricate or silently exclude.
2. **Burned account.** Declare actual stage-nine assignments for the eight existing
   Burned identities, with matching types, passed/burned dates and no due date;
   `2000 + subjectID` preserves existing 2308 for Beggar. Retain required relation
   subjects, explicitly assigning or locking other catalog members instead of
   inheriting misleading state badges. Choose current level explicitly (4 fits
   this cohort), not maximum catalog level. Generate Summary/queue eligibility,
   Progress stages and Extra Burned membership from these assignments. Preserve
   local practice isolation. Wire confirmed resurrection back to this same
   account before claiming SUBJECT-035: all exposed Burned actions must support
   their declared assignment identity, not just 2308. Use the fixed study clock;
   a caller-declared returned assignment is not an inferred official SRS interval.
3. **Critical account.** Declare one identity-matched low-accuracy subject (301
   preserves the current Progress target), its assignment and explicit statistic
   with internally consistent counts/percentage. Introduce a shared, persisted
   statistics source consumed by Progress and Detail; the existing 32 sample
   events are not complete lifetime history and must not be presented as such.
   If statistics extend the account envelope, make that an explicit versioned
   model decision. Keep any retained 302 statistic in that same source. Critical
   membership already uses non-hidden statistics below 75%
   (`WaniKaniCore/Persistence/ProgressSnapshot.swift:343–352`). Today SRS/apprentice
   totals must use the same assignments; this alone does not prove the website's
   full critical-information presentation under TODAY-011.

For each ordinary persona, reuse `admitInitialAccount` (`5661–5702`) **before**
constructor metadata writes, with a declared persona seed revision and fixed
study profile. Restore matching data unchanged; refuse old/mismatched namespaces
without clearing or reseeding. Preserve explicit `-UITestScenario`, scripts and
dedicated probe flags outside ordinary admission. Do not copy active's 32-event
seeding loop into newUser: it indexes a nonempty assignment array (`8313–8325`).
Active/empty's repaired initial passed credit and revision logic stay untouched.

## One meaningful coherence seam, then manual acceptance

Use one actual-root Swift Testing seam parameterized by the three ordinary named
personas, with explicit expected identities rather than reimplementing filters.
Through existing Today, Progress, catalog/detail and Extra factories, compare
new-user zero account totals; the exact Burned IDs/stages; and critical 301's
identical statistic/membership across Progress and Detail. Repeat read-only
refresh and same-namespace root reconstruction: the admitted account, history,
full-sync time and statistics must remain unchanged. Trap production construction
and assert zero outbound requests/account mutations, allowing only expected local
reader/session metadata. This exposes cross-reader data seams, not static labels.
No new test or runtime API is proposed solely to inspect private storage.

Burned mutation acceptance remains a separate required check: a fixture-only
confirmed resurrection must remove exactly that ID from Burned and update all
readers; failed/unconfirmed responses must not publish. Practice completion must
not change its stage/history. Existing admission tests can supply neighboring
compatibility checks rather than creating another broad storage suite.

After each implemented persona, root/QA must manually exercise the exact routes,
refresh/relaunch and relevant safe fixture actions in Light/Default, Dark/Default,
Accessibility Medium and representative VoiceOver; compare read-only official
Helium surfaces and record unobservable live prerequisites. Never resurrect or
otherwise mutate the owner's live account. These source findings cannot stand in
for AUTH-012 or any visual/manual requirement.

## Technical Analysis

Problem: three named personas still assemble legacy diagnostic readers; burned
mutation state and critical statistics introduce extra sources of truth beyond
missing shared-account admission.

Solution proposed: admit explicit versioned seeds, route eligible readers through
the same account, and close those two extra publication/statistics boundaries.
This commit changes only the plan; implementation, focused runtime evidence and
manual parity verification remain outstanding.
