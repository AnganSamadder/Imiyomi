# Review queue clock — ce1 material shared-integration review

Independent bounded source/spec review of /Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/review-queue-clock-main-20261011, branch feat/review-queue-clock-main-20261011, HEAD417d0190e2faa4d4af6f697984d4d81070b0d358 against ce1c4a33c318c009ee17f4f443d33ce875b8519d. No b1 placeholder product/pixel QA repeated. Only this ignored worker note is written; no source/project/index/evidence edit, build, UI, Simulator, browser, network, cleanup, commit or push.

Skills used: code-review, change-safety, swift-concurrency, Swift Testing and XcodeGen. Applicable repository AGENTS reviewed. Swift mode is5.0 in project.yml/generated settings; no explicit SWIFT_STRICT_CONCURRENCY/default-actor/upcoming-feature override found in those files. StrictFixtureAudit is the app's fixture-audit compilation condition, not proof of Swift6 complete checking. No migration/toolchain change recommended.

## Verdict

**Scoped CLEAR.** No actionable new correctness/security/spec defect found in the material AppContainer/RootAppRuntime/project integration or the three imported contracts. Current native/manual acceptance is **not** established by this review. Root's native16methods/25expected executions and committed same-namespace manual replay remain separate gates.

## Technical Analysis

- Problem: the old Review fault branch must be composed onto the accepted Community/Ground main without restoring stale shared blobs, coupling retry deadlines to study time, or re-arming a consumed429.
- Solution: the inspected diff narrowly adopts the canonical active seed for ordinary rateLimited, passes an operational retry clock into the actual Review model, persists a separate validated queue-start marker and keeps explicit legacy bootstrap probes unchanged. Native/manual proof must follow for this integration.

## Safety facts and exact trace

1. **A preserved namespace cannot authorize marker repair or a second429.**
   - AppContainer.swift:5784–5835 admits under existing synchronous initialAdmissionLock. Both envelope and marker encode before setPersistentDomain; that two-key write occurs only after the entire domain was checked empty. Existing nonempty namespaces must already contain a valid matching envelope and marker; no key-by-key reseed heuristic.
   - :5847–5876 validates formatVersion1, matching studyProfile/accountKind rateLimited and seedRevision. consumeQueueStartRateLimit first requires canonical profile/revision and loads the admitted envelope, then reads/validates/marks consumed under the same lock with no await/suspension. Invalid preserved data throws before its defaults.set. requiredSeedRevision prevents load's historical missing-envelope fallback from writing a fresh seed on this path.
   - Account save changes only the confirmedProjection key (:5922–5925); marker lives separately at reviewQueueStart429.v1. Later account/session saves do not replenish it.
   - Fresh marker policy is opted in only by usesCanonicalReviewQueueRateLimitAccount (:8423–8430/:8742–8744), not merely any fixture429 or diagnostic selector. Legacy/script/extra-selector paths retain existing behavior. Admission precedes seedPersistentScenario at:8765 and later Community metadata writers.
   - Scope limit: UserDefaults+NSLock are **same-process** coordination, not cross-process synchronization/crash-transaction durability. Documentation/tests explicitly keep that limit.

2. **Queue operational time cannot change the admitted persona's study clock or weaken production composition.**
   - :2127 reviewOperationalClock defaults Date() as before. Actual makeReviewsViewModel at:2272–2287 passes it to repository and model now; studyNow remains fixtureStudyNow, backed by fixed studyProfile. Lesson studyNow/settings/freshness continue using their previous dates.
   - RootAppRuntime.swift:1782/1811/1874/1978 threads a Sendable closure through the DEBUG fixture branch only. Production fallback does not receive/use it. Explicit fixture-selection precondition, Release refusal, production-construction audit and raw deny-all transport trap remain in place.
   - Bootstrap override at:2103–2104 is ready only when container has the admitted rateLimited profile. Verified authentication retains its existing suspension branch at:1614–1620. Explicit legacy reviewRateLimited probes have no canonical profile and retain bootstrap429.
   - Canonical rateLimited chooses the ordinary active content seed while retaining .rateLimited fault behavior/three-second queue error. Active/empty/firstLessons/critical/workload branches remain scoped by their prior predicates; new Boolean membership adds only the ordinary rateLimited profile.

## Actor/lock correctness

UITestReviewStartState.shouldFail at AppContainer.swift:5524–5538 increments the volatile attempt count on its actor, then awaits the projection-store actor. consumeQueueStartRateLimit is synchronous actor-isolated code with a synchronous NSLock closure; it does not suspend while owning the lock or recursively acquire it through load/save. The actor hop occurs before lock acquisition. Two independent start-state/store actors for one runID serialize their read/validate/consume through the static admission lock; an already consumed marker returnsfalse rather than falling back to each actor's failure counter.

Existing unprofiled/legacy accounts receive nil from consume and continue their old in-memory failureCount path. Actor reentrancy does not create a second persistent marker consumption; tests deliberately claim repository consumption only, not simultaneous ViewModel cooldown publication.

## Tests and registration

All three imported files were read through EOF and are byte-identical to original cf8aeeb4c14fc050cda2f5e077eedef1ac2dc39f:

- FixtureCanonicalReviewQueueRateLimitTests: ordinary authenticated startup (not factory-only bypass), injected lock-backed advancing operational clock, saved deadline/early retry suppression across root reconstruction, eventual12-item blank queue, later reconstruction without429 re-arm, untouched Today/Progress/account/accepted+pending ledgers and production audit.
- FixtureCanonicalReviewQueueRateLimitAdmissionTests: missing/corrupt/foreign-seed marker cases compare whole persistent domain and raw data before/after refusal; independent roots asynchronously consume exactly one429 and one queue while preserving account bytes/other marker fields. UUID-owned namespaces and explicit prepareFixtureProcessRelaunch prevent strict-ledger duplicate traps.
- FixtureCanonicalReviewQueueBootstrapTests: explicit legacy reviewRateLimited retains bootstrap429 before any queue attempt with no canonical studyProfile/production construction.

project.yml adds the three files plus existing AuthenticationFixtureRootStateTests to the bounded integration target, and the three suite selectors plus two exact auth selectors to strict selectedTests. Current generated strict scheme reflects those additions. No broad WaniKaniTests target is newly adopted.

Planned count is internally consistent:
- 4 queue/admission/bootstrap methods →6 executions (marker refusal has3cases).
- 3 existing load-refusal/retry methods →4 executions (one2case parameterized method).
- 2 auth methods →8 executions (seven selectors + cancellation).
- 4 single-method neighbors: actual strict root, writable Community filter, Ground reconstruction, active lesson allowance →4 executions.
- Total13methods/22executions;3 Romaji width/composition/Return methods add3 → **16/25 expected**, not a test result.

Strict registration retains existing Community insertion/category/writable-filter, Ground and all prior source/scheme entries; diff is additive9 project lines. This does not certify all broadly whitelisted methods or compilation of an entire target.

## Shared-neighbor and evidence preservation

RootAppRuntime material diff touches only fixture operational-clock threading and admitted bootstrap override; Community TopReplies/spoiler repository code is outside the changed hunks. AppContainer Community factories are unchanged; new content predicate does not match communityLoaded. FirstLessons/Ground initial admission/display branch is not rewritten. Inventory and evidence-index are byte-unchangedce1→417 (375/96–168–762); no new verdict effect is claimed.

The ce1 README accurately calls historical packets historical, lists original/integration identity separately, and labels current native/manual results pending/blocked-verification. No current pass follows from imported b1/c029 images, old green logs, parse/source review, or this disposition. Existing missing/corrupt marker fixtures are modified only by their own deliberate test setup; not a source migration or permission to repair owner stores.

## Cheap checks / remaining gates

Performed immutable shared diffs, source through caller/lock/admission/consumer paths, all3contracts and README, project/generated strict registration inspection, imported-test identity comparison (equal), source/test/project diff-check (PASS), registry/inventory unchanged comparison (equal). Worker branch remains dc753, unrelated files untouched. No worker compiler, parse, native job or actual UI/website interaction.

Remaining root-owned gates: actual16method/25execution focused result with no skips/traps, committed installed app identity, ordinary authenticated startup and real eligible Retry (no extended/reset cooldown), blank Submit/Return/no grade, Today-card return, same preserved namespace relaunch, four-mode focus/placeholder/recovery samples and read-only official comparison. Spoken VoiceOver/targets/orientation need direct evidence; no full family/whole requirement acceptance. If root's ongoing job reveals a compiler/test failure, inspect that new evidence before acceptance or any change.
