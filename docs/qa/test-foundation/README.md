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

The native fixture host refuses production dependency construction even with injected mocks or in-memory stores. Keep its skip list intact unless a suite is deliberately moved to a safe execution lane. A default native pass does not certify those skipped classes.

- Routing and account ownership: `SubjectNavigationDismissalTests`, `SubjectNavigationSuspensionTests`, `NativeAccountTransitionBoundaryTests`, `RootReviewAccountEffectScopeTests`, and selected fixture methods in `AppContainerTests`.
- Settings and onboarding: `SettingsHubSaveStateTests`, `PreferencesManagerTests`, `AuthenticationRecoveryStateTests`, `AuthenticationSignInCoordinatorTests`, plus their focused UI journeys.
- Search: native `SubjectSearchModelTests` and `SubjectSearchMatcherTests`; real `SubjectSearchRepositoryTests` requires the OS-denied Core lane.
- Notifications: native fake-backed Settings recovery tests; real `NotificationManagerTests` requires the OS-denied Core lane.
- Persistence and submission: real `PersistenceManagerTests`, `SessionManagerCompositionTests`, `ReviewSubmissionAPITests`, `ReviewMutationRepositoryTests`, and `ReviewAnswerPersistenceRepositoryTests` require the OS-denied Core lane. Native review-session tests cover fake-backed grading, atomic answer/Undo, uncertain submission and restoration decisions.

The Core lane must compile only Core-compatible tests and run under proven OS network denial with isolated stores, defaults and credentials. Clearing fixture selectors in an unrestricted process is not a substitute. The legacy SwiftPM membership and strict-audit script target selection still need repair before those entry points can supply evidence.

## Verification

At the initial repair candidate, native `build-for-testing` succeeded with the complete canonical test target and no source overlay. The baseline failed in the four retired files and the duplicate recovery declaration. A real `Scripts/test-unit.sh` run executed all three `AccountSessionCleanupTests` on an isolated iPhone 17 Simulator, iOS 26.0.1, with zero failures/skips. Its result-count and runtime-warning checks passed. This is a focused pass, not a broad-suite result.

The shell contract `Scripts/Tests/unit-test-entrypoint-tests.sh` exercises the real unit wrapper, supervisors and validator with disposable Xcode stubs. It checks ordinary/focused counts, zero-start/skipped rejection, runtime warnings, failure status and incomplete expectations. Those checks verify orchestration, not app behavior. No app UI or phone behavior changes in this slice.
