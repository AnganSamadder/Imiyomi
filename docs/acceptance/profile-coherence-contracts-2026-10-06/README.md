# Workload and fault-account queue contracts

The bounded fixture repair is committed locally as `ac9b7aa80d6ac2fae99638732ed0145ad03e8056` on `fix/fixture-account-review-coherence`. It gives Today and Reviews the same due identities for highWorkload, offline and submissionFailsOnce. This packet records automated and static evidence. It does not claim manual Simulator acceptance or full parity.

Supporting inventory IDs are TODAY-003/004/007, REVIEW-001/002/024/025 and AUTH-013. Their existing verdicts remain unchanged. Independent QA owns the pending `docs/acceptance/profile-coherence-manual-2026-10-06/` packet. Its plan and execution evidence are not integrated at this checkpoint. The additional interruption, pending-submission and final-submission steps in QA's plan receive no credit from this contract run.

## Acceptance criteria and repair

1. highWorkload has 200 distinct due assignment/subject pairs and 40 future pairs. Both features use the same due identities. Accepting one removes only that pair and changes Today200 to199 while retaining the future forecast.
2. offline and submissionFailsOnce model the active account's twelve due pairs. Their read or submission fault changes the operation result, not the underlying account data. Failed submission leaves the accepted set and due queue unchanged. Retrying the retained payload accepts one pair and changes Today12 to11.
3. Explicit subjectRecovery and progressRecovery probes retain their initial failure and subsequent retry behavior. Subject recovery retains its stale-cache indication. Specialized single-radical selectors and scripted probes keep their isolated seeds.
4. The real strict fixture host constructs and exercises the typed root feature factories without admitting production dependencies or outbound requests.

AppContainer replaces only the retained Review fixture's assignment, subject and queue entries. It preserves fault counters, delays, recovery configuration and the start-state actor. Account-level fault content uses activeMidLevel only when no explicit legacy scenario, script or single-radical selector is present.

The pure `HermeticHighWorkloadSubjectCatalog` contains240 numeric radicals with unique meanings and IDs1000 through1239. IDs1000 through1199 are due, and1200 through1239 are future. Every mnemonic identifies this as synthetic workload content. There are no invented official URLs, readings, media or subject relationships. This proves identity and queue behavior, not official mixed-subject content parity.

## Focused automated evidence

Result bundles and complete quiet logs remain in ignored `.local/project-ops/` paths. Root read the full logs, result summaries and test trees. All runs used iPhone17 Simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iOS26.0.1 build23A8464, the WaniKani-StrictFixtureAudit scheme and configuration, unique run namespaces, explicit fixture/network-denial environment guards and no parallel testing. No full clean build or full suite is claimed.

| Run and exact retained path | Source and result | Scope |
| --- | --- | --- |
| `.local/project-ops/profile-coherence-red-20261006.xcresult`, matching `.log` | Failed, exit65. Five methods, six executions: three passed model tests and three failed profile executions. Zero skipped or expected failures. Finished2026-10-06T16:08:13.302Z. | High-workload Reviews repeated subject151 while Today used1000 through1199; acceptance left Today200. Both fault queues were single-item while their legacy Dashboard was empty. These are product contract failures, not infrastructure or expected test failures. |
| `.local/project-ops/profile-coherence-green-20261006.xcresult`, matching `.log` | Passed, exit0. Twenty methods,27 executions, zero failed/skipped/expected failures. Finished2026-10-06T16:11:00.420Z. AppContainer blob `0ad18b40a8d25a355999bff903ce5669d3cb2c32`. | Three catalog methods, two profile methods and15 Community coordinator methods. This earlier source still had the legacy-recovery normalization defect; it is not final compatibility evidence. Community callback line-wrap tests protect their own unchanged seam. |
| `.local/project-ops/profile-coherence-compatibility-20261006.xcresult`, matching `.log` | Passed, exit0. Eight methods, ten executions, zero failed/skipped/expected failures. Started2026-10-06T16:14:49.020Z, finished2026-10-06T16:15:55.332Z. AppContainer blob `9376dc785adb303d18fab9229629ef123e83a5a3`, matching committed repair `ac9b7aa8`. | Final profile repair, legacy recovery regression, active/priority neighbors, historical restoration and real strict host/root gates. |

The eight final methods were:

- `RootFactoryScenarioIsolationTests/highWorkloadDashboardAndReviewsShareDueAssignments()`.
- `RootFactoryScenarioIsolationTests/faultProfileDashboardAndReviewsShareDueAssignments(scenario:)`, offline and submissionFailsOnce.
- `RootFactoryScenarioIsolationTests/explicitLegacyRecoveryScenarioRetainsFailureAndRetry(scenario:)`, subjectRecovery and progressRecovery.
- `RootFactoryScenarioIsolationTests/activeAccountDashboardAndReviewsShareDueAssignments()`.
- `RootFactoryScenarioIsolationTests/activeAccountPriorityZeroSelectorKeepsReviewStagesCoherent()`.
- `RootFactoryScenarioIsolationTests/legacyPendingReviewRequiresUnambiguousFixtureIdentity()`.
- `RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()`,31 constructed/exercised root factories.
- `HermeticFixtureRootAdmissionTests/strictHostIsFixtureBeforeExplicitRuntimeConstruction()`.

Independent review found that shared fault normalization erased legacy recovery states. The explicit `-UITestScenario` guard resolves that finding. The reviewer confirmed the exact final source blob statically; root inspected the runtime output. No independent duplicate build or test run is claimed.

## Rendered website reference

Root inspected https://knowledge.wanikani.com/widgets/reviews/ through Computer Use in Helium Incognito on October6 at approximately12:19–12:20 EDT. The rendered page has a cyan Knowledge header, white article and Reviews heading. Its illustrated card has the example count15, a short explanation and a Start Reviews action. The Priority Reviews section shows total15 beside Apprentice8 and explains the two counts separately. The appearance/theme/customization controls are part of the guide's illustration, not live controls used by this audit.

No account is required. No live study action or owner Dashboard tab was opened in this observation. Native app Today must preserve due-item semantics; its Review question counter has a different unit. The guide does not establish an authenticated session's counter, offline presentation, retry, interruption or completion behavior.

The screenshot was inspected inline. The documented native browser-control API provides no durable screenshot export, so this URL/time/structure observation is retained instead. A scroll attempt returned `noWindowsAvailable`; selecting Helium again and using PageDown reached the article. Failed UI attempts are not credited as observations of additional states.

## Remaining checks and limits

The committed Debug incremental build finished with exit0; root read its complete empty quiet log at `.local/project-ops/profile-coherence-committed-build-20261006.log`. Built debug dylib SHA256 is `979da73060cecb3e0a277f7e1363983e7d9b50cdf10a73ed713cfb15d5c18647`. This is a committed-app build, not a clean build or final full suite. Independent QA received the exclusive UI/Simulator/Helium lease at16:23UTC for installation, installed-hash confirmation and manual profile comparison.

Manual profile interaction and sequential native/website comparison are pending in that packet. Appearance, Dynamic Type, spoken VoiceOver, full device/orientation coverage and live transient states are not passed by these tests. No live-account mutation, credentials or private account values were used. Nothing was pushed. No exclusions are approved.

The high-workload lesson queue and Progress aggregate remain separate known persona gaps. This repair does not certify their consistency. Synthetic radical-only workload content does not cover paired kanji/vocabulary questions. The existing accepted-ID ledger has sequential restoration evidence, not crash-atomic persistence proof. Production response-loss reconciliation still lacks an authoritative read API and must not blindly resubmit.

## Technical Analysis

Problem: high-workload and fault profiles advertised account counts independently of their one-subject Review seeds. Replacing whole fixtures would also erase their fault behavior. An initial normalization guard affected explicit recovery probes.

Solution: share due identities, retain operational state, use an explicit synthetic workload catalog and preserve legacy selectors. Focused contracts prove this bounded repair; manual and visual acceptance remain separate gates.
