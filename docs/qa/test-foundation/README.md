# Test foundation

Accepted main `4771cde` could not compile its canonical native unit target: four files referenced retired APIs, and two recovery suites shared a declaration name. `test-unit.sh` also defaulted to a scheme absent from the manifest. This repair restores full compilation and usable, isolated verification lanes. No production app/Core behavior changes.

Generate both Xcode projects with `make -C apps/ios generate`. All 212 current unit-test sources remain in the canonical Xcode target: 97 are Core-compatible and 115 require the native app. Runtime selectors do not bypass source compilation.

## Runnable lanes

Run native commands from `apps/ios`, using an explicitly owned Simulator and reusable DerivedData.

| Entry point | Scope and boundary |
| --- | --- |
| `Scripts/test-unit.sh` | Generated `WaniKani-Unit` scheme and shared fixture plan; ordinary minimum 205 executed unit tests, no UI minimum. |
| `Scripts/test.sh` | Combined fixture unit/UI entry point; existing ordinary minima remain 205 unit and four UI tests. Inspects the app container's transport marker. |
| `scripts/test-token-verification.sh` from repository root | All 54 default Core contract suites under mandatory OS network denial, isolated stores and credentials. Supports repeated `--filter REGEX`; unmatched/skipped-only success fails. |
| `Scripts/test-native-contracts.sh` | 35 production-composition methods with application-policy transport denial. Requires an owned Simulator UDID and uses the separate `ComponentContracts` app identity. |
| `Scripts/test-strict-fixture-audit.sh` | Actual `WaniKaniIntegrationTests` target: 11 positive checks and two negative checks, with named-bundle minima and runtime-warning validation. |

Focused native runs require both `IOS_FOCUSED_MINIMUM_UNIT_TESTS` and `IOS_FOCUSED_MINIMUM_UI_TESTS`, with at least one positive. Skipped tests do not satisfy minima. Failure propagation and runtime-warning checks remain active. The unit wrapper accepts exactly one fresh, scheme-matching xctestrun from its successful build; another scheme's stale artifact cannot be substituted.

The native component bundle is `com.angansamadder.wanikani.componentcontracts`, with its own app container and default Keychain access group. Debug/Release retain `com.angansamadder.wanikani`. Built Info, Simulator container and embedded simulated application-identifier were inspected. Only the Core lane claims OS sandbox denial; native lanes use application policy.

On the tested Xcode 26 installation, method-level Swift Testing selections and exclusions in schemes/plans alone were ineffective. The component wrapper forwards its plan's identifiers explicitly. Both ordinary fixture wrappers explicitly forward exclusions from the shared plan through `test-plan-skips.py`. Focused component calls retain their exact selectors, including under macOS Bash 3.2. No construction, transport, runtime-warning or count guard is relaxed.

## Coverage boundaries

The fixture host correctly refuses production constructors, including ones supplied mocks or in-memory stores. Its plan routes all 54 already-executed Core suites to the OS-denied Core lane and 35 native composition methods to the isolated component host. All source still compiles. Five existing scheme-only exclusions moved into the effective shared plan; five local-file/mock-player audio regressions returned to fixture execution.

- Navigation/account ownership: `SubjectNavigationDismissalTests`, `SubjectNavigationSuspensionTests`, `NativeAccountTransitionBoundaryTests`, `RootReviewAccountEffectScopeTests`, and fixture `AppContainerTests`.
- Settings/onboarding: `SettingsHubSaveStateTests`, `PreferencesManagerTests`, `AuthenticationRecoveryStateTests`, `AuthenticationSignInCoordinatorTests`, and affected UI journeys.
- Search: native matcher/model tests; real `SubjectSearchRepositoryTests` in Core.
- Reminders: native fake-backed Settings tests, isolated native scheduler composition, and real `NotificationManagerTests` in Core.
- Persistence/submission: Core persistence, session, request and mutation contracts; native fake-backed grading, Undo and recovery tests. A default fixture pass cannot certify routed Core/component coverage or failing recovery tests.

Discourse HTTP contracts run in Core. Native Community tests retain app-only participant selection and fixture encoding, with matching Core parser contracts for the actual payload. Fixture ports preserve canonical identities, recovery selectors across relaunch, valid account admission before ledger corruption, account-effect drainage, and frozen request/response timestamps. A held-store race now waits for its actual continuation instead of a yield count. Community pagination restoration supplies its required snapshot/recovery stores.

## Retired tests

Four files referenced implementations absent from accepted main `4771cde`. Removing them does not remove current production behavior or reintroduce retired APIs.

| Removed suite | Current behavior and coverage |
| --- | --- |
| `ReviewsViewModelTests` | `ReviewSessionViewModelTests/test_load_whenNoAssignments_setsEmptyState`, `test_load_andSubmitCorrectAnswers_completesSession`, `test_submit_completeItem_defersCommitUntilNext`; `ReviewSessionLoadRefusalTests` covers failure/retry. The current interaction grades, then advances explicitly. The removed immediate-advance assertion described the retired interaction. Its two local snapshot helpers had no external callers. |
| `AccountTransitionFixtureIsolationTests` | `AccountSessionCleanupTests` verifies revision invalidation before cleanup, ordering, failure latches and retry. `RootReviewAccountEffectScopeTests` and `NativeAccountTransitionBoundaryTests` verify held-effect draining, replacement, cancellation and late token verification. The retired coordinator's journal/tombstone protocol is absent. |
| `CommunityAccountTransitionCleanupParticipantTests` | `CommunityNavigationStorageBoundaryTests` verifies namespace confinement, symlink refusal, unknown-file preservation, missing namespaces and revoked writers. Fixture `AppContainerTests` verifies reconstruction and failed sign-out retry. The retired ten-participant manifest/preparation protocol is absent. |
| `DurableAccountCommunityCleanupAccessTests` | The current navigation-storage tests protect the relevant namespace and writer boundaries. They do not establish the removed implementation's fsync, crash receipt or descriptor-pinning guarantees. Those guarantees are not claimed for the current architecture. Future storage changes need regressions against the actual owner. |

Both valid recovery suites remain. The core-only declaration now matches its file, `AuthenticationRecoveryStateTests`, avoiding a name collision with the app's `AuthenticationRecoveryViewModelTests`.

## Verification

| Check | Observed result |
| --- | --- |
| Complete canonical native target | Compiles without a source overlay. |
| Core default selection | 289 XCTest + 147 Swift Testing cases passed (436 total); all 54 named suites completed. OS probe confirmed permission denial. Real unmatched filter rejected. |
| Isolated native components | 33 XCTest + two Swift Testing cases passed (35 total), zero failures/skips; transport-marker, count and runtime-warning checks passed. Focused one-method Swift Testing command also passed. |
| Strict fixture audit | 11 positive checks covering 46 parameterized cases, plus two negative checks passed; both named-bundle minima/runtime checks passed. |
| Native fixture repairs | 16 XCTest + three Swift Testing cases passed, zero failures/skips; repeated incremental build accepted a fresh matching xctestrun. |
| Navigation foundation | Three Swift Testing checks in the dismissal/suspension suites passed through both ordinary guarded wrappers (unit and combined fixture paths). This is state/ownership coverage, not manual tool-navigation acceptance. |
| Explicit exclusion probe | Selecting only the two excluded bootstrap methods executed zero tests and was correctly rejected by the count guard, without a constructor trap. |
| Relaunch/storage check after owned Simulator restart | Three fixture methods passed without the earlier preferences warnings. |
| Wrapper/result-validator contracts | 13 real-wrapper stub scenarios and the result-validator regression script passed; these verify orchestration, not app behavior. |

The broad fixture suite is **not green**. The latest broad attempt logged 1,235 unique XCTest methods passing and 53 failing out of 1,293 started. Five starts lack a normal pass/fail line, including platform checks and timed-out methods. A later partial Swift Testing batch reported 172 tests with three issues. The run was interrupted after constructor/admission traps; final xcresult metadata is unavailable. These log counts are not a completed suite result and must not be added into a claimed broad total.

Three unchanged failures reproduced separately after the Simulator restart, without preferences warnings: radical `Meaning` versus the current `Radical Name` label, raw versus actionable lesson error wording, and removal of an assignment versus removal of its forecast day. Other broad failures still need classification. See [known broad failures](known-broad-failures.md); none are skipped or changed merely to claim success.

The unchanged `ui-test-safety-contract-tests.sh` fails a source-text assertion for the removed `PassThroughAPITokenValidator`. It is not reported as passing. Independent source reviews found and resolved selection, isolation and Bash issues. No UI, phone, accessibility or physical-performance acceptance is implied by this compile/entrypoint repair.
