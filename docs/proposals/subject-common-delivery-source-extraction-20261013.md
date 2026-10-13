# Subject/common delivery source extraction

Extracted the eight assigned source/test files into `publish/subject-common-readers-20261013` at `a94f09e6c940ca3f0f6c3d91bd3b6866ff124bdf`. Initial Git status was clean. Original branches and worktrees remain untouched.

## Exact source fidelity

I applied accepted Git diff hunks with apply_patch to existing files and used apply_patch to add the three accepted test files. Post-base path history contains only the approved commits below. Every resulting file's Git blob hash matches its accepted `65e6cc81` blob exactly. The combined accepted eight-file delta is 1,213 insertions and 16 deletions.

| Assigned file | Accepted source commits | Verified resulting Git blob |
| --- | --- | --- |
| `apps/ios/WaniKani/FeaturesApp/Subjects/ViewModels/SubjectDetailViewModel.swift` | `30a9b4a2 + d6550623` | `4f8641e69e4f858c596a3e8310e3e518de3af41d` |
| `apps/ios/WaniKani/FeaturesApp/Subjects/Views/SubjectDetailView.swift` | `30a9b4a2 + d6550623` | `dca56e7b77135d2eaf99a5bc6bafde9087e0f974` |
| `apps/ios/WaniKaniTests/ViewModelTests/SubjectAdjacentLoadingTests.swift` | `30a9b4a2 + d6550623` | `aaad8043f93e3239f2976c864008ac362e05d5e2` |
| `apps/ios/WaniKaniTests/FixtureIsolation/SubjectAdjacentHeldRootTests.swift` | `c3997c3b + 5d7cd218` | `a2696d686f6bef4a9665b12ba9fa25929a4d60af` |
| `apps/ios/WaniKaniTests/FixtureIsolation/CommonNamedAccountReaderContractTests.swift` | `65e6cc81` | `b66776493487c74a882d38237dff56340ac66363` |
| `apps/ios/WaniKani/FeaturesApp/Statistics/Support/ProgressPresentationPolicies.swift` | `cb49bb45` | `8f54889d9d8bacddfa0e32e4a88ca7310a9985f9` |
| `apps/ios/WaniKani/FeaturesApp/Statistics/Views/ProgressOverviewView.swift` | `cb49bb45` | `4b06f2d679491976c99bb76c82e5d6618722775b` |
| `apps/ios/WaniKaniTests/ViewModelTests/ProgressOverviewViewModelTests.swift` | `cb49bb45` | `0ac1a9ed151a3bffd8854196fa0edcbc8dd9e92f` |

The existing files received only accepted deltas. No refactor, migration, new behavior or Community source change was added. The earlier Subject loading/interruption tests, held-read task cleanup and common-account assertions remain byte-identical to their accepted source.

## Ownership and handoff

This worker changed only the eight files above and this report. AppContainer, RootAppRuntime, project.yml, generated project, index and evidence remain root-owned. Root's concurrent AppContainer and RootAppRuntime edits were visible in the final Git status; this worker did not write either file.

Root owns the shared extraction from `c3997c3b`, `5d7cd218` and `65e6cc81`, plus the seven scoped project entries from `98886478`, `c3997c3b`, `cb49bb45` and `65e6cc81`. The two Subject registration entries from mixed `98886478` do not require its Community registration entries. Existing accepted evidence and current manual results must retain their original source labels.

No build, compile, parse, test, native job, GUI, network, store or device operation was run. No commit or push was made. Fidelity checks used Git history/diffs and hash-object only. Exact source equality is not a compile or runtime claim for this extracted branch. Root will finish shared wiring/registration and verify delivery after the native lane is free.

The skill checks preserved the accepted MainActor ownership, cancellation handling, awaited test cleanup and isolated UUID namespaces. They did not introduce a newer Swift/SwiftUI API or alter the accepted implementation.

Technical Analysis:

- Problem: accepted Subject/common repairs needed extraction without bringing unfinished Community changes from shared feature history.
- Solution: applied only the approved eight-file deltas to the clean accepted baseline and verified all eight resulting blobs against the accepted source. Shared integration and execution remain with root.
