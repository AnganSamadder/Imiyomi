# Subject/common delivery integration review

No actionable finding in the scoped source review. Root's composed AppContainer, RootAppRuntime and project.yml changes retain the accepted Subject/common behavior without introducing a dependency on unfinished Community code. This is a source-only clear, not a compile, test, generated-project or runtime result.

Reviewed on `publish/subject-common-readers-20261013`, baseline `a94f09e6c940ca3f0f6c3d91bd3b6866ff124bdf`. The three-file diff contains 148 insertions and 14 deletions. This worker wrote only this report. Source, project, index and evidence packets remain untouched.

## Exact reviewed hashes

Git blob hashes identify the full working files at review time. They intentionally differ from the complete feature-branch blobs, which also contain excluded Community work.

| Shared file | Accepted base blob | Reviewed working blob |
| --- | --- | --- |
| `apps/ios/WaniKani/AppFlow/AppContainer.swift` | `13788359cbf14e3a3c1e9a8c3ae587d1cc20efe2` | `2e4c8bba923adc20468fccc122c8d0df0f4fa594` |
| `apps/ios/WaniKani/AppFlow/RootAppRuntime.swift` | `8286d2e591cf1ec9d5c67c0781a765f87000be22` | `de9d19504724e3c7236914ce9c8d557ed6b19510` |
| `apps/ios/project.yml` | `46cc5fc840ad814ba04cbf4570d4690d5c093d56` | `2b3864d892c1440c5f0faecd53f7f7094b740dd5` |

All eight extracted source/test files were rehashed and still match their accepted `65e6cc81` blobs. Their exact hashes and allowed source origins are retained in `docs/proposals/subject-common-delivery-source-extraction-20261013.md`. Prior review of those unchanged blobs remains applicable.

## Dependency and compile-context checks

- AppContainer's new container flag at line 2124 defaults to false. UITestProgressRepository's two added constructor arguments default to false at lines 3946/3947, and its existing call site supplies both at lines 2400/2401. No other constructor needs a new mandatory argument.
- The composed Subject/common code matches its accepted feature-branch code. Comparing these three working files to `65e6cc81` shows excluded Community changes and scoped test-selection placement, not a changed Subject/common implementation. No CommunityPollVotingRuntime, poll admission or session-boundary API is required by the new reader path.
- Existing base APIs supply the typed script selector/adapter, checked account admission, ReviewStatistic payload, accountAndReviewStatistics, fixed study profile and manual loading controller. The extracted root tests use the existing makeValidatedContainer signature and audio provider. SubjectAdjacentHeldRootTests lines 390/391 resolve the throwing selector before entering #require.
- project.yml adds exactly seven scoped entries. CommonNamedAccountReaderContractTests is a source at line 125 and selection at 272. SubjectAdjacentLoadingTests and SubjectAdjacentHeldRootTests are sources at 154/155 and selections at 288/289. ProgressCriticalItemsEmptyMessagePolicyTests is selected at 271 and lives in the already-registered ProgressOverviewViewModelTests source at 132. No missing Community class was registered. Existing app/Core host dependencies remain in place.

## Isolation and compatibility checks

Two safety facts determine this delivery: old namespaces must refuse the new policy before constructor metadata writes, and held-read release must stay confined to the selected fixture operation.

AppContainer lines 8482-8492 admit the Subject account only for the typed adjacent-read selection, active account and known launch flags. Lines 8511-8515 admit common history/reference policy only for explicit ordinary active/empty/high-workload with no script/lifecycle or other diagnostic flags. The reader policy is returned only after account admission at line 9204. Production factories and dedicated diagnostic policies are unchanged by this diff.

Revisions remain scripted Subject 2 and explicit common active/empty/high-workload 3/3/1. Fresh input normalization occurs at line 8859. After checked admission, the constructor replaces its candidate arrays with admitted account arrays rather than transforming restored values. The high-workload checked path at 8955 also precedes seedPersistentScenario at 8979 and later scoped metadata creation. The existing store compares the persisted revision/profile before any write on a nonempty domain at lines 5840 onward.

Progress and Detail read the same admitted statistics/assignments. No lifetime record or account origin is generated for the newly admitted policies, while the retained Review events remain available. The fixed study clock controls Today availability. The Critical empty-copy policy preserves the distinction between absent lifetime statistics and zero correctness.

RootAppRuntime's only change from the accepted base adds subjectDetailAdjacent to the held-read allowlist. The existing controller requires fixture admission, a held selector and the manual-control flag. It releases that selected executor operation before the separate Settings gate branch. No production constructor, credential lookup, network call or broad persistence access was added in the reviewed diff. These source facts do not prove interception of every possible runtime access.

## Verification limits and handoff

No compiler, parser, generation, test, native job, GUI, Simulator, network, fixture-store or foreign-store operation was performed. No commit or push was made. Checks used source inspection, Git diffs/history and hash-object. No new review/test campaign is proposed.

Root must run its already-planned generation and focused delivery verification after the sole native lane is free. Historical feature-branch GREEN/manual evidence keeps its original source identity; it cannot certify this extracted branch before that execution. Any later change to the hashes above requires review of the new delta.

Technical Analysis:

- Problem: the shared extraction could omit a required member/registration or broaden fixture admission while excluding Community work.
- Solution: reviewed the composed call sites, selector boundaries, admission ordering and seven project entries against the accepted base and unchanged extracted files. Found no actionable source defect; executable verification remains with root.
