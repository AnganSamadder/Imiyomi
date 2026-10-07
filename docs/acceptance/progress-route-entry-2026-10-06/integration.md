# Progress route-entry repair — focused integration

October 6, 2026. Baseline red `205754a2`; implementation `8eaeb04f`, plus root activation binding. This is automated/source evidence, not manual acceptance.

Root passes `isRouteActive: selectedTab == .statistics`. Progress uses its cancellable active-route task to load or refresh the retained model. Concurrent entries join a read, cancelled waiters detach, cancelled responses cannot publish, and generation ownership protects newer refresh state. Configuration and repository-provided sync dates remain intact. Production re-entry performs its existing Review/Statistic GETs and history save; this is not a cache-only read or full synchronization.

Independent reviewer inspected the implementation and cancellation coordination; no concrete new defect found. Root read the full diff/plan and wired the route input. Product blobs:

- ViewModel `0b28dd80cdd8ffdc60fc771bcff5d644889baded`
- View `56bea2a14abf80811303bd6f27d7403cd21c425b`
- Root `e20e9421df293019096d03ec7deb71a27b106430`
- Focused test `1818ddbf68f33bad7c238dc069472fbe022d7f26`

Sole owned process98285/session26278 exited0. Start19:31:49.058 UTC; finish19:33:19.822 UTC. Strict scheme, isolated67109 iPhone17/iOS26.0.1/23A8464, deny-all fixture guards, unique `progress-route-entry-green-20261006` run/result, compatible DerivedData, parallel testing disabled. Complete quiet log read; full structured outputs parsed and every executed test node inspected.

Six methods/executions passed, zero failed/skipped/expected: three repaired route-entry regressions, actual active account seed/freshness and confirmed transition/restoration neighbors, and Search dismissal. Exact [summary](green-summary.json) and [test tree](green-tests.json) preserved. The requested nonexistent `HermeticFixtureRootAdmissionTests/strictRootFactoryNeverConstructsProductionDependencies()` selector matched nothing: **no execution credit**. Existing actual-root isolation from the earlier clock packet remains separate; AppContainer is unchanged. No redundant rerun or suite-wide result claimed.

Manual QA must repeat baseline Progress → one Ground lesson/Part review → route re-entry before Refresh on a committed build, plus tab/sheet/relaunch and appearance checks. The prior `e1c42339` failure and compact table crowding remain preserved. Guru terminology, Ground reader mismatch, Part fixture placeholder, software keyboard, spoken VoiceOver and full parity remain open. No inventory promotion.

Technical Analysis: explicit Refresh already obtained the correct account snapshot; the missing trigger was active-route invalidation. Focused tests now protect that trigger and cancellation behavior without changing account rules, freshness provenance, or the production transport policy. Committed-build manual and visual evidence are still required.
