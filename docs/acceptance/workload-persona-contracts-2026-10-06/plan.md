# High-workload lesson and Progress account contracts

Date: October 6, 2026. Inspected source: `ac9b7aa80d6ac2fae99638732ed0145ad03e8056`.

The integration owner approved the two bounded fixture-account contracts below on October 6, 2026. Test code was added but not executed in this worker. No website observation or Simulator interactions were performed for this plan. It does not establish feature parity or promote inventory verdicts.

## Confirmed source findings

- `highWorkloadLessonQueue` produces assignments 10000...10079 by cycling the three ordinary lesson subjects 100, 101, and 102. `availableLessonSubjectIDs` retains duplicates, so Today reports 80 while the lesson picker/study queue repeatedly teaches the same three identities. Assignment-based removal and restoration exist; they do not make the subject identities distinct.
- `fetchLessonQueue` batches available lessons using study settings and the daily allowance. Saved `remainingAssignmentIDs` restore in their saved order through `loadPersistedLessonSession`. These public repository methods provide a direct test seam; no private persistence representation is needed.
- High-workload Dashboard and Reviews now use 240 distinct synthetic radicals: 200 due and 40 future, all at SRS stage 2. The browser catalog includes these subjects with `.inReviews` state.
- `UITestProgressRepository.fetchProgress` instead generates a new assignment for every browser subject, with IDs starting at 20000 and stages calculated from array position. Because the workload subjects are level 1, all receive generated stages 5...9, rather than the account's stage 2. Progress therefore presents them as passed/Guru-or-higher even though Dashboard and Reviews show Apprentice work. It substitutes these generated assignments whenever the catalog is nonempty.
- On a second read in the active legacy scenario used by highWorkload, Progress generates 33 reviews instead of 32 and changes `lastSyncDate` from fixture anchor minus 300 seconds to the anchor. Subject catalog sync remains anchor minus 300 seconds. No account mutation or shared synchronization causes either change. Refresh can therefore manufacture activity and inconsistent freshness.

## Proposed acceptance checks

1. The high-workload account contains 80 distinct available lesson assignment/subject pairs, in deterministic order. These subjects are explicitly synthetic, have unique local identities, and do not overlap the 240 review subjects. Today and the full lesson availability queue both report 80.
2. The ordinary configured batch is the corresponding ordered subset of that availability queue, respecting existing batch size and daily allowance. Saving an interrupted session and reconstructing the root with the same namespace restores exactly its saved remaining pairs/order and study position.
3. Accepting one local lesson completion removes only that pair from availability, leaves 79, updates Today, and remains removed after root reconstruction. This checks successful-return persistence; it makes no crash-atomicity claim.
4. The ordinary workload Progress snapshot is a closed level-1 account with exactly 320 unique subjects and assignments: 80 distinct stage-0/unstarted lessons (subject IDs 8000...8079, catalog state inLessons) plus the same 240 workload review pairs (subject IDs 1000...1239) and their original availability times/stage 2. Every review subject is inReviews; the account has exactly 240 Apprentice radicals and zero Guru, Master, Enlightened, or Burned items. Today reports 80 total available lessons; the quota-limited main metric is not the full availability count.
5. A read-only Progress refresh leaves account activity and SRS membership unchanged. Catalog and Progress freshness identify the same shared account snapshot; a timestamp may advance only if the fixture explicitly models a shared synchronization event.
6. Both journeys use rooted isolated fixture factories, preserve explicit one-item/recovery probes, and record no external requests. Numeric/synthetic content must remain clearly identified and must not be represented as official WaniKani subject-content evidence.

## Minimal proposed test seam

- One root contract for the lesson journey using `makeFixtureLessonSessionRepository`, `fetchAvailableLessonQueue`, `fetchLessonQueue`, checked session persistence, and `completeLesson`; compare public Dashboard count before/after and use `prepareFixtureProcessRelaunch` before root reconstruction.
- One root contract for Progress using `makeProgressOverviewViewModel`, `load`, `refresh`, and its public `ProgressSnapshot.assignments`, `learningState`, SRS counts, activity, and freshness. Compare the workload cohort with `container.dashboardAssignments` and catalog freshness obtained through `makeSubjectCatalogViewModel`.

Implemented contract names in `RootFactoryScenarioIsolationTests.swift`:

- `highWorkloadLessonsPreserveDistinctQueueAndRestoration`
- `highWorkloadProgressPreservesAccountAssignmentsAndFreshness`
- `highWorkloadLongHistoryPreservesDiagnosticLessonTimeline`

Independent review tightened the ordinary Progress contract to the exact 320-subject account above. It also identified an explicit diagnostic exception: `-FixtureProgressLongHistory` must retain the existing `FixtureProgressActivityProfile.longHistory` lesson-start timeline and profile reference date, rather than inherit the ordinary workload assignment dates. The added single root regression compares lesson activity dates/counts with that public profile and requires activity at its reference-date boundary. Other diagnostic selectors remain outside this change.

The tests use the existing root helper whose production-constructor closure traps. Each fixture root has a unique namespace, and reconstruction clears only process admission through the existing relaunch helper. No external requests are allowed after any journey. Lesson content checks are limited to identity and ordering; numeric fixture material does not prove official content parity.

The original Progress test covers the initial account snapshot and a read-only refresh. The accepted-publication contracts below now specify the remaining shared transitions, but their execution and manual evidence are still required. The successful-return lesson restoration check also does not prove crash-atomic persistence.

Only test source and this plan changed. No broad test suite, exact content assertions, production-interface changes, or Xcode/Simulator jobs were added. Root owns the shared account/catalog implementation and integration lane. Manual acceptance and read-only official comparison remain separate required gates after the fixture repair. Expected-red status is inferred from inspected source; no execution result is claimed.

## Accepted mutation publication follow-up

The integration owner approved two further bounded root contracts after manual high-workload testing found static cache projections. They exercise the same successful mutation/finalization hooks used by the product; no debug synchronization button or private storage access is introduced.

- `acceptedLessonCacheProjectionIsSharedAndRestored`: complete one queued lesson with an explicit fixture timestamp, then observe stage 1/startedAt, catalog inReviews, Apprentice 240→241, exact one additional lesson activity, total lesson availability 80→79, due reviews remaining 200, and the original 40 future assignments unchanged. A same-namespace reconstruction and duplicate completion must retain that state. Read-only refresh must not invent activity or advance the canonical full-sync timestamp.
- `acceptedReviewFinalizationCacheProjectionIsSharedAndRestored`: use public prepare→submit→accepted→finalize methods for one exact review payload. Verify the accepted receipt identity/stage 2→3, journal removal, shared assignment stage 3, due reviews 200→199, Apprentice remaining 240, exactly one additional dated/total review activity, and unchanged catalog membership/full-sync time. Reconstruct the root and repeat the same journaled payload; transport recording must show one successful submission overall and Progress must not double count.

`ProgressSnapshot` exposes aggregate activity, not raw persisted Review events. The test therefore checks the exact accepted Review receipt, its single successful mutation record, and matching one-event aggregate deltas; it does not claim direct inspection of a private event table. The original future assignment cohort is compared by identity and complete snapshot. No universal four-hour lesson interval is assumed: any newly scheduled availability must come from the implementation's declared authoritative fixture projection.

These contracts are expected red against the static projection implementation and have not been executed by this worker. Active-mid-level shared transitions, failure/crash atomicity, and manual acceptance remain separate work.

## Confirmed-cache recovery boundary

Two additional root contracts target publication failures using existing public fixture APIs:

- `acceptedLessonResponseLossDefersCachePublicationUntilReconciliation` injects accepted response loss through the existing lesson selector. Before reconciliation, including after root reconstruction, Progress must retain stage 0/unstarted/inLessons and Apprentice 240. Confirmed reconciliation publishes stage 1 and the original start time once, with Apprentice 241/inReviews. Reconstruction and repeated reconciliation preserve the same assignments/activity without another successful submission.
- `acceptedReviewFinalizationFailurePreservesCacheUntilRetry` accepts a journaled Review, invokes `failNextPersistenceWriteForTesting`, and verifies that failed finalization leaves the stage-2 cache/history unchanged and the exact accepted journal intact. Reconstruction followed by finalization retry publishes stage 3 and one Review, clears the journal, and survives another reconstruction without a new submission.

These tests constrain the confirmed cache and Review recovery envelope to move together at the publication boundary. They do not simulate a process kill at every filesystem write or establish general crash atomicity. The pending lesson's server-side acceptance may already exist while the confirmed local cache still awaits reconciliation. No private persistence access or additional test seam is used. Both tests remain unexecuted in this worker; the integration owner owns test and manual validation.

An independent wiring review found that the routed `makeReviewsViewModel` constructed its repository separately from the fixture repository helper. `highWorkloadReviewsViewModelPublishesAcceptedCacheState` therefore exercises the real factory: load, answer the displayed radical with its supplied primary meaning, await grading, then await Next/finalization. It checks the stage-3 cache, one dated review activity, Today 199, one successful submission, and reconstruction with no resubmission. The activity date comes from the public graded attempt because this factory owns its completion clock. This is a ViewModel integration contract, not manual Simulator evidence, and remains unexecuted by this worker.

## Preserved namespaces and explicit probes

- `preservedWorkloadLegacyAcceptanceCannotInventConfirmedCache` seeds the historical completed-assignment and accepted-start byte envelopes in a fresh synthetic namespace without a confirmed cache. Public Progress, catalog, and Today readers must all expose the exact preserved-fixture error and no pristine data. Both legacy envelopes must remain byte-for-byte unchanged; server-side acceptance is not imported as client confirmation.
- `workloadSingleRadicalProbeRetainsJournaledFinalization` selects the explicit single-radical probe alongside highWorkload and runs prepare→submit→finalize for its known assignment 51/subject 151. The journal clears without a workload-projection identity error. This deliberately isolated probe does not establish full account coherence.

Only legacy compatibility setup and preservation checks access the historical UserDefaults keys. No projection-private key is inspected. These contracts remain unexecuted in this worker.

`firstDirectReviewSubmissionPreservesUnconfirmedReadableCache` covers fresh initialization order: start the public fixture review queue and submit one review directly before any Dashboard, Progress, catalog, or mutation-journal read. Subsequent cache readers must succeed, with the assignment still at stage 2 and the original 32-review history because raw acceptance is not confirmed finalization. Today and the queue suppress the accepted assignment (199 remaining). Reconstruction preserves readable unconfirmed cache state without another POST. The test uses no private cache key and remains unexecuted by this worker.

## Native detail progress reader

Manual acceptance on product `c98d425c` found that native detail for completed lesson subject 8000 showed a fabricated Guru assignment and fixed past/future dates while Progress correctly showed Apprentice I. `confirmedWorkloadSubjectDetailSharesAssignment`, parameterized for a lesson and a review, targets the actual `makeSubjectDetailViewModel` factory and public `load`/assignment fields after confirmed publication and root reconstruction.

For lesson 8000/assignment 10000, detail must show stage 1 and the exact accepted lesson start time. For review 1000/assignment 1000, detail must show stage 3 and retain the original assignment start time. Both must use radical type, inReviews catalog state, no passed/burned date, and unknown (`nil`) next availability supplied by these confirmed fixture resources. Detail's complete assignment and full-sync timestamp must match Progress. This does not infer a universal SRS interval or test private display labels. The contract is unexecuted in this worker; the integration owner will retain the focused red/fix and manual evidence.
