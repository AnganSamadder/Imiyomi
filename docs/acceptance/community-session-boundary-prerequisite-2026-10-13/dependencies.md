# Session prerequisite host inputs

Prepared only, October 13, 2026. No compiler/test/probe or other job ran.
The publish source/extraction/review is unchanged. Root owns execution.

October14 execution addendum: root ran `host-checks.sh resumed-20261014-01`
after free space recovered to13GiB. All three compiler logs are empty; the full
probe/test log reports OS permission denial errno1 and two tests passing in
0.014seconds. Exit receipt is0 at denial-probe-and-tests. Fourteen source hashes
are retained in `results-resumed-20261014-01/`; VM, test and AuthStores match the
original fingerprints below. These are current host VM checks, not native/root,
SwiftUI, manual, live-authorization or full-parity acceptance. Root restored one
goal-scoped keep-awake helper bound to the verified desktop PID659; the earlier
normal-sleep statement describes the worker's preparation only.

The source-backed closure is the original0de ten Core files minus absent
CommunityPoll.swift and CommunityPollVoteWireContract.swift. It includes the
actual DiscourseAPIClient, DiscourseContracts, DiscourseError, CommunityAuthStores,
PolicyEnforcedURLLoader, NetworkRequestPolicy, NetworkError and KeychainWrapper.
Contracts supply the session protocol/outcomes; AuthStores supplies the injected
recorder; NetworkRequestPolicy supplies production-construction audit types.
API/loader/error files retain the original real Core compilation boundary.
No protocol/model copies or poll imports are introduced. Closure compatibility
still requires actual compilation; source inspection is not a PASS.

WaniKani compiles only the actual CommunitySessionViewModel. Tests compile only
the unchanged CommunitySessionBoundaryAvailabilityTests and the small runner.
Exactly two existing methods are discoverable:

- productionReviewCannotPromiseHandoff
- reviewCannotErasePresenceOrBypassCleanup

The tests use synthetic in-memory recorders. They never instantiate a default
production store, Keychain or API client. Compiling those existing generic types
does not access their resources. The only socket attempt is the existing local
127.0.0.1:9 permission-denial probe under OS deny-all, before test execution.
The unchanged canonical probe refuses all fixture marker presence, requires
EPERM/EACCES, then execs the test binary within that same sandbox.

The Runner and deny profile preserve the original entry-point and network-denial
behavior; only the Runner type name describes this slice. I read the full original
session host script and canonical Runner/deny/probe sources before drafting.
The fresh script also refuses ANY presence of the three fixture environment
markers, including blank values, without clearing them. It accepts one lowercase
alphanumeric/hyphen stage name, requires this exact publish cwd, and refuses
existing scratch/results. Every run records14 source hashes, three full compiler
logs, the complete probe/test log and phase/exit status. No historical output is
overwritten. Existing two test methods/assertions remain unchanged.

After root grants one bounded lease, proposed exact command from
/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/publish-community-session-boundary-20261013:

```sh
sh docs/acceptance/community-session-boundary-prerequisite-2026-10-13/host-checks.sh extracted-01
```

Results are
`docs/acceptance/community-session-boundary-prerequisite-2026-10-13/results-extracted-01/`.
Compiled artifacts/cache are
`.local/community-session-boundary-prerequisite-20261013-extracted-01/`.
The script uses the original Xcode toolchain, MacOSX26.0 SDK, Swift5/DEBUG and
Testing plugin/framework paths. There is no Simulator, App host, shared-project
generation, source-feature edit, broad parser or new test coverage.

Disk remains an execution risk at root's reported891MiB. I checked only the two
exact historical canonical cache paths
`.local/community-session-truthful-host-20261012/module-cache` and
`.local/community-related-status-host-20261013/module-cache`; both are absent.
No compatible shared cache is admitted or reused. The script uses its own fresh
stage cache. Root must decide adequate disk margin before execution; output/cache
size is not known and no capacity/success estimate is claimed. If a proven cache
is later admitted, root must review an exact-path amendment first.

Source invariants remain exact original hashes:

- VM: `5873f9c3f08dfb4b43cde4767e1f755bb33e5a5c04a389167e28b4e387d3a702`
- Test: `7e500ae1302b269d376acc70bf6278908b2f1fbcee35a31d5434c20f0ef4405b`
- AuthStores: `f39b64c9445ec58ab34da0c6a1352c73ce4692b68cf6a553dd5bd8d18e93b7bd`

A successful rerun would verify these two actual VM contracts on current Core,
not Root/AppContainer, SwiftUI, native compilation/manual, live authentication
or whole Community acceptance. Before-extraction missing interfaces were a
compilation prerequisite; do not invent a new behavioral RED from them.
Normal Mac sleep and all owner/device/store reservations remain unchanged.

## Technical Analysis

- Problem: the historical host script references poll sources absent from the
  publish base, while native verification is held by disk/infrastructure.
- Solution: prepare the eight-source actual Core closure and unchanged two-method
  VM rerun with fresh outputs, strict marker refusal and existing OS denial.
