# Shared-account Extra Study — focused integration

October 6, 2026. This packet verifies the read-only fixture adapter, not complete Extra Study parity.

## Source and executed checks

Tested parent checkpoint: `dd5d9a7c`, with the reviewed adapter and registrations below. The source diff remained unchanged throughout the successful run.

| Tested source | Git blob |
| --- | --- |
| AppContainer.swift | `e94f8cd897b55adddd2bba18d5fbc0ef2743362f` |
| project.yml | `65bc8c57bd104ad6826a001946baf60145e40ab3` |
| HermeticExtraStudyEligibility.swift | `738327e74db5204e8260045652d7c5216c60874d` |
| FixtureExtraStudyAccountTests.swift | `cc30035203a339bd069fadf433b62f3aaede0172` |
| FixtureExtraStudyAdoptionTests.swift | `e2178c1660ef8d8a1c303a46a661a5f202c2ea4c` |

Root owned the sole expensive lane. Scheme `WaniKani-StrictFixtureAudit`, device `67109B9F-D2FE-42FD-83E0-92AAE86306DD` (iPhone 17, iOS 26.0.1, build 23A8464), compatible isolated DerivedData, disabled parallel testing, deny-all transport and unique run/result ID `extra-shared-reader-registration-rerun-20261006`. Selected suites: FixtureExtraStudyAccountTests, FixtureExtraStudyAdoptionTests, HermeticExtraStudyEligibilityTests, ProgressRouteEntryTests; actual root methods strictHostAdmitsOnlyTheActualFixtureRootGraph() and activeAccountConfirmedStudyTransitionsShareReadersAndRestoration().

Process 68536 exited 0. Complete quiet log and complete structured summary/tree were read. Result interval: **19:58:28.513–19:59:51.789 UTC**. Exact [summary](green-summary.json) and [test tree](green-tests.json): **10 methods / 14 executions passed; zero failed, skipped or expected failures**. Both requested root methods executed; there is no unmatched-selector credit.

- Account eligibility and local practice: one method / two account executions, active and high workload. Both Today and Extra Study expose canonical membership; wrong feedback, saved embedded three-item queue, reconstruction, retry and completion preserve protected account bytes, accepted assignment IDs, projection and empty mutation/outbound recorders. Five active question prompts and three high-workload prompts complete three subjects, not 240 items.
- Extra-only saved-session adoption: one execution. A complete embedded old subject-301 cursor survives profile admission and root reconstruction byte-for-byte while fresh availability comes from the account. This does not cover every malformed, IDs-only or upgrade format.
- Pure eligibility: three methods / six executions. Assignment ordering and stage/visibility rules, latest-correct exclusion, inclusive window boundary and nil/negative/zero/positive clock translation.
- Progress route-entry neighbors: three executions covering confirmed re-entry, retained error and cancelled held read.
- Actual root isolation and confirmed-account restoration: two executions. These exercise the real fixture graph with production-construction traps and deny-all checks, not a mocked replacement root.

## Earlier attempts and repair boundary

The [behavioral red](red-integration.md) remains distinct: two account executions failed before practice because both consumers used immutable diagnostic prefix membership.

The first integration attempt, process 31214, exited 65 **before any tests**: the new helper had not been registered in the explicit app source list. Exact [compiler log](compile-attempt.log) and [zero-test summary](compile-summary.json) are preserved. The single targeted repair added that source registration in project.yml; no test expectation was weakened. This failed attempt is not the behavioral red and receives no execution credit.

## Technical Analysis

One root-owned factory now supplies the same repository construction to Today and Extra Study. Only an admitted account projection plus its immutable study profile creates a read closure. The closure reads a validated actor snapshot, derives eligibility using the fixed study date, and translates the mistake deadline into the caller's operational clock. It gives Extra Study no account mutation interface. Existing diagnostic selectors retain the prior prefix/fault/freshness path; saved embedded practice content is independent of refreshed eligibility.

Source review found no actionable issue in the adapter, helper or compatibility boundary. The compact Progress spacing change compiled alongside these checks but has **no new pixel-level acceptance** from them.

## Remaining gates

Fresh committed Debug build, manual canonical availability/practice/regular-study delta journey, Light/Default, Dark/Default and Accessibility Medium comparisons, keyboard/focus, final read-only Helium Extra Study and Item Spread observations, and spoken accessibility where obtainable remain pending. Initial official reference is recorded in the behavioral-red packet; it does not substitute for final comparison. No live owner study, setting, resurrection or Community mutation was performed. No push or inventory verdict promotion.
