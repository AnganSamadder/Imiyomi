# Test entry points

The canonical native unit target compiles every file under `apps/ios/WaniKaniTests`. Runtime selectors do not avoid compilation. Generate both Xcode projects with `make -C apps/ios generate`.

`Scripts/test-unit.sh`, run from `apps/ios`, now has a generated `WaniKani-Unit` scheme. It uses the same hermetic test plan as `WaniKani` and selects only `WaniKaniTests` for execution. The ordinary unit minimum remains 205 executed tests. Focused runs require both `IOS_FOCUSED_MINIMUM_UNIT_TESTS` and `IOS_FOCUSED_MINIMUM_UI_TESTS`, with at least one positive. The unit wrapper validates result identity, executed counts and runtime warnings, and propagates test failures. The combined `Scripts/test.sh` retains its 205-unit/4-UI defaults and app-container transport inspection.

## Retired tests

Four files referenced implementations absent from accepted main `4771cde`. Removing them does not remove current production behavior or reintroduce retired APIs.

| Removed suite | Current behavior and coverage |
| --- | --- |
| `ReviewsViewModelTests` | `ReviewSessionViewModelTests/test_load_whenNoAssignments_setsEmptyState`, `test_load_andSubmitCorrectAnswers_completesSession`, `test_submit_completeItem_defersCommitUntilNext`; `ReviewSessionLoadRefusalTests` covers failure/retry. The current interaction grades, then advances explicitly. The removed immediate-advance assertion described the retired interaction. Its two local snapshot helpers had no external callers. |
| `AccountTransitionFixtureIsolationTests` | `AccountSessionCleanupTests` verifies revision invalidation before cleanup, ordering, failure latches and retry. `RootReviewAccountEffectScopeTests` and `NativeAccountTransitionBoundaryTests` verify held-effect draining, replacement, cancellation and late token verification. The retired coordinator's journal/tombstone protocol is absent. |
| `CommunityAccountTransitionCleanupParticipantTests` | `CommunityNavigationStorageBoundaryTests` verifies namespace confinement, symlink refusal, unknown-file preservation, missing namespaces and revoked writers. Fixture `AppContainerTests` verifies reconstruction and failed sign-out retry. The retired ten-participant manifest/preparation protocol is absent. |
| `DurableAccountCommunityCleanupAccessTests` | The current navigation-storage tests protect the relevant namespace and writer boundaries. They do not establish the removed implementation's fsync, crash receipt or descriptor-pinning guarantees. Those guarantees are not claimed for the current architecture. Future storage changes need regressions against the actual owner. |

Both valid recovery suites remain. The core-only declaration now matches its file, `AuthenticationRecoveryStateTests`, avoiding a name collision with the app's `AuthenticationRecoveryViewModelTests`.

## Coverage boundaries

The native fixture host refuses production dependency construction even with injected mocks or in-memory stores. The shared test plan now owns the native skip list. Five existing scheme-only exclusions have moved into that plan because Xcode ignored them when the plan was active. No source is excluded from compilation. Keep production-component execution in its separate safe lane. A default native pass does not certify those skipped classes.

- Routing and account ownership: `SubjectNavigationDismissalTests`, `SubjectNavigationSuspensionTests`, `NativeAccountTransitionBoundaryTests`, `RootReviewAccountEffectScopeTests`, and selected fixture methods in `AppContainerTests`.
- Settings and onboarding: `SettingsHubSaveStateTests`, `PreferencesManagerTests`, `AuthenticationRecoveryStateTests`, `AuthenticationSignInCoordinatorTests`, plus their focused UI journeys.
- Search: native `SubjectSearchModelTests` and `SubjectSearchMatcherTests`; real `SubjectSearchRepositoryTests` requires the OS-denied Core lane.
- Notifications: native fake-backed Settings recovery tests; real `NotificationManagerTests` requires the OS-denied Core lane.
- Persistence and submission: real `PersistenceManagerTests`, `SessionManagerCompositionTests`, `ReviewSubmissionAPITests`, `ReviewMutationRepositoryTests`, and `ReviewAnswerPersistenceRepositoryTests` require the OS-denied Core lane. Native review-session tests cover fake-backed grading, atomic answer/Undo, uncertain submission and restoration decisions.

The Core lane must compile only Core-compatible tests and run under proven OS network denial with isolated stores, defaults and credentials. Clearing fixture selectors in an unrestricted process is not a substitute. SwiftPM now lists 96 Core-compatible sources and 115 native-only files explicitly. All 211 files still belong to the canonical Xcode unit target. The Core runner retains all prior default selectors, adds newer guarded contracts, supports repeated `--filter REGEX` arguments, and rejects unmatched or skipped-only success.

The native component scheme runs 26 production-composition assertions outside the fixture process. `Scripts/test-native-contracts.sh` requires an explicitly owned Simulator and uses a separate `ComponentContracts` app identity, `com.angansamadder.wanikani.componentcontracts`. This gives the host its own app container and default Keychain access group. Debug and Release retain `com.angansamadder.wanikani`. The combined wrapper inspects the selected host's own transport marker. This lane uses application-policy transport denial; only the Core lane claims OS sandbox denial.

The fixture plan routes those 26 methods and the guarded Core suites to their respective lanes. Five mocked-player/local-file audio regressions now run in the fixture lane. No meaningful test is removed merely to avoid a runtime guard.

`Scripts/test-strict-fixture-audit.sh` now selects the actual `WaniKaniIntegrationTests` target. Its original positive and negative checks remain selected, including the previously missing platform fixture source. Each phase validates its named bundle's executed count and runtime warnings. The ordinary validator still requires `WaniKaniTests` by default; another target cannot satisfy that count.

## Verification

At the initial repair candidate, native `build-for-testing` succeeded with the complete canonical test target and no source overlay. The baseline failed in the four retired files and the duplicate recovery declaration. A real `Scripts/test-unit.sh` run executed all three `AccountSessionCleanupTests` on an isolated iPhone 17 Simulator, iOS 26.0.1, with zero failures/skips. Its result-count and runtime-warning checks passed. This is a focused pass, not a broad-suite result.

The shell contract `Scripts/Tests/unit-test-entrypoint-tests.sh` exercises the real unit wrapper, supervisors and validator with disposable Xcode stubs. It checks ordinary/focused counts, zero-start/skipped rejection, runtime warnings, failure status and incomplete expectations. Those checks verify orchestration, not app behavior. No app UI or phone behavior changes in this slice.

The first broad native attempt started 31 cases: 25 passed, five production-container tests trapped, and cancellation was recorded as a sixth failure. It was stopped after repeated fixture-host constructor failures. `AppContainerTests` mixes fixture assertions with production composition; its production cases need a separate isolated execution lane. This is an inherited runtime-selection blocker, not a broad pass. No count or fixture-construction guard was weakened.

The repaired Core default selection passed 264 XCTest checks and 147 Swift Testing checks, zero failures. The mandatory OS sandbox probe confirmed network permission denial before execution. A real unmatched filter exited 1. The isolated native component selection passed all 26 cases with zero failures/skips; its built bundle identifier and separate Simulator data container were checked, and the wrapper passed transport-marker and runtime-warning validation.

Three stale test assumptions were updated without changing production behavior. The basic review completion fixture now uses one fixed clock for the frozen request and accepted response. Two account-cleanup assertions now require retired handles to reject reads, then inspect cleanup through a new store or the isolated persistence store.

The unit wrapper now accepts exactly one fresh, scheme-matching xctestrun from its successful build phase. It cannot fall back to another scheme's old artifact. Shell contracts cover stale artifacts and component-host marker inspection, alongside the count, failure, and runtime-warning cases. The result-validator contracts also reject substituting an integration bundle for the ordinary unit bundle, and the reverse.

The legacy `ui-test-safety-contract-tests.sh` currently fails a source-text assertion for the removed `PassThroughAPITokenValidator` declaration. That file is unchanged by this repair. It is not reported as a passing gate. Native broad, strict admission, and repeated incremental unit receipts are recorded below once their final runs complete.
