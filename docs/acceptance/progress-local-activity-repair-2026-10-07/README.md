# Retained Progress activity repair

The production repository now reads committed retained review activity instead of the deprecated Reviews collection. The two preserved failing contracts pass. Progress presents the inputs as partial retained history, keeps known counts when catalog details are absent, and withholds accuracy for periods containing unknown question shapes.

Source commits are `1d65e626` for the repository/calculation repair and `9fe3b715` for presentation and focused presentation tests. Both start from `c7149b4f`. This is automated core evidence and a pending manual packet, not full Progress parity or UI acceptance. No inventory verdict or shared evidence index changed.

## Safety and scope

`PersistenceManager.fetchRetainedReviewActivityChecked()` projects immutable completion dates, subject/assignment IDs and incorrect-answer counts from historical rows. It includes older positive-ID rows and locally submitted negative-ID rows. It neither reads mutation journals nor writes history. Missing dates and negative counts throw typed errors; storage failures propagate. Existing accepted finalization and account clearing remain the write authorities.

`ProgressSnapshot` uses one calculation path for retained inputs and its source-compatible genuine `ReviewData` adapter. Known radical/kana-vocabulary events have one question; known kanji/vocabulary events have two. Unknown question shape preserves counts/dates but makes accuracy unavailable in the affected current or previous period independently. `activityCoverage` defaults to `.retainedLocalHistory`, including available assignment lesson-start dates. A core synchronization date does not establish complete history.

The UI preserves existing period/configuration controls and the All Time count-only extension. It distinguishes no retained reviews from unavailable question details, qualifies Days Studied and Heat Map inputs, and labels account creation separately. Catalog absence no longer hides retained activity. A true level-one no-study state requires explicitly injected complete study-history coverage; production coverage remains unavailable. Today still has a separate unchecked daily-count read, outside this repair.

Inventory IDs were read from `apps/ios/designs/reference/parity/inventory.json` at `c7149b4f`. All listed rows remain partial. This repair covers only their retained-data components:

| IDs | Bounded relevance |
| --- | --- |
| PROGRESS-007, PROGRESS-014, PROGRESS-015, PROGRESS-016, PROGRESS-017 | Retained review days, completed counts and calculable accuracy. |
| PROGRESS-009, PROGRESS-010, PROGRESS-012, PROGRESS-013, PROGRESS-036 | Partial empty state, explicit new-user evidence, refresh/read failure, source and account-origin qualification. |
| PROGRESS-022, PROGRESS-023, PROGRESS-024, PROGRESS-028, PROGRESS-029, PROGRESS-030, PROGRESS-035 | Existing period/heat-map calculations consume retained inputs. Controls, layout, navigation and complete website periods are not certified here. |
| TODAY-012, TODAY-017, TODAY-029 | Shared-day count continuity is relevant. No Today route, card, comparison or read-failure acceptance is claimed. |

PROGRESS-031, PROGRESS-034 and PROGRESS-037 retain their separate guidance, appearance and streak limitations. Retained rows do not recover unavailable complete website history or offerings.

## Executed checks

The preserved RED source is commit `96be7489`, test blob `8ce8841ec5d3720bdb7be4de9a58c53dbe23cb37`. Its original result and exact invocation remain documented by `a141a284` and `1284cfa1`. The repository source at the RED checkpoint and at `c7149b4f` has the same SHA-256, `265890e25a1bae263414a2f63e6fea080a610ea4c4dd065e5eaf0a892c41e420`. No redundant RED run was made.

- [Preserved complete RED output](expected-red-preserved.log) is byte-identical to the original evidence. Two Swift Testing declarations failed with six expectation issues after local journal preconditions passed. SHA-256 `095dcc778f393afb8899fc06833ea2ed8ada612bad1e6061a7821ecc821cc5cd`.
- [Original contracts after repair](preserved-contract-green.log) executed the byte-identical test file before adding checks. Exit 0, two Swift Testing declarations passed, build 98.40 seconds. SHA-256 `0c42b2d574b0472707097f965ef6866e6835266552420d46f158226bbe6ecf33`.
- [Final core output](core-green.log) records exit 0, six existing XCTest snapshot tests and 17 Swift Testing declarations in two suites. ProgressLocalActivity has eight declarations and 13 cases; ReviewMutation has nine declarations. No failures/skips/expected failures were reported. SHA-256 `8589f368cd2fca3db2805c384b69bbd4587ceec07f1e29a382e1ab7cb863e4d5`.

The focused checks cover retained accepted activity, reconstruction excluding prepared/uncertain mutations, supported statistics with no deprecated GET, checked read failure, malformed rows, account clearing, known question shapes, and independent current/previous unknown accuracy. Existing mutation tests protect ambiguous-response, accepted-marker and finalization boundaries. Reconstruction uses the same in-memory store; it is not a disk/process relaunch.

Each invocation first proved OS network permission denial with `errno=1`. Fixture selectors were removed only inside that denied child. Tests use in-memory account stores, UUID-scoped preferences, synthetic token text and in-process transports. No live account, credential source, outbound transport, Xcode, Simulator or Helium job ran in this worker.

The ignored SwiftPM overlay contains only the local `WaniKaniCore` dependency and symlinks to the exact repository test/model/mutation/helper sources. Manifest SHA-256 is `4012203207f67a7412bc5ab4a6217e1647e84ca805ad82e7e4945086b4a41e79`. Final repository-test SHA-256 is `1506bd0917cd117e2ccfba79a250774f2393d0ae73416b13c8c6389c6294a121`.

Exact final invocation, in this worktree:

```sh
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' /usr/bin/env -u WANIKANI_NETWORK_DENY_ALL -u WANIKANI_UI_TESTING -u WANIKANI_UI_TEST_RUN_ID python3 scripts/probe-network-denial.py swift test --disable-sandbox --package-path .local/project-ops/progress-local-activity-core-20261007 --scratch-path .local/project-ops/progress-local-activity-core-20261007/.build --jobs 2 --filter 'ProgressSnapshotTests|ReviewMutationRepositoryTests|ProgressLocalActivityRepositoryTests' > .local/project-ops/progress-local-activity-core-20261007/final-core-green.log 2>&1
```

The original-contract GREEN invocation used the same package/scratch paths with `--filter ProgressLocalActivityRepositoryTests`, redirecting to `preserved-green.log`. Final output reports an 8.10-second incremental build, XCTest start at `2026-10-07 02:29:52.379`, Testing Library 1085 and platform `arm64e-apple-macos14.0`. The authored [summary](summary.json) is not a generated test result bundle.

## Pending integration and manual gates

Swift parser validation passed for all four edited Statistics production files and the existing VM test file. It is not typecheck or rendered UI evidence. Four new `ProgressRetainedActivityPresentationTests` declarations, five cases, await root's Xcode lane, together with the updated `ProgressOverviewViewModelTests`. The tests cover catalog-independent retained counts, explicit complete-history new-user policy, unavailable versus empty/zero accuracy, and nonzero snapshot retention after checked refresh failure.

On a committed guarded fixture build, root should record the actual product hash, run namespace and appearance before these checks:

1. Launch the existing `activeMidLevel` fixture with `-FixtureProgressLongHistory -FixtureProgressCorrectPercentage`. Inspect retained wording, current/previous counts, All Time count-only behavior, recorded study days and separately labeled account creation. The deterministic profile uses January 2025 as dense and February 2025 as explicitly empty. Lock/unlock a day and month, navigate periods, and inspect visible/spoken totals. Do not interpret this synthetic history as API recovery.
2. Repeat with `-FixtureProgressAccountOriginMissing`. The missing date must not alter known retained counts or invent a coverage start.
3. Use existing `read.progress.refresh.immediate.fail-once-offline.retainLoadedData` in a separate diagnostic namespace. Confirm old nonzero content remains with the refresh-error notice and recovers. This exercises presentation retention, not the production local-store failure mechanism.
4. Launch the explicit `newUser` fixture without long-history selectors. Its injected complete history must preserve the meaningful Ready to begin state. Do not reuse this as proof that a returning level-one empty cache is new.
5. Repeat Today to Progress, Refresh and same-run relaunch, then Light/Default, Dark/Default, Accessibility Medium and VoiceOver. Root must compare the retained-history caveat and period semantics against read-only official rendered evidence. No live study or account mutation is permitted.

The existing fixtures do not expose retained events with a missing catalog/unknown question shape, a returning-account empty local journal, or a specifically checked-local-store failure. Those manual states remain unverified until root supplies an approved diagnostic projection. Core/VM contracts are not substitutes for those interactions. Complete account history, official streak/offerings and website-equivalent past-period coverage remain unavailable.

## Technical Analysis

- **Problem:** Progress ignored committed local review rows and treated an empty deprecated collection as its activity source. Its presentation also implied full history and guessed accuracy when question details were absent.
- **Solution:** Read checked retained facts, preserve partial coverage/counts, calculate accuracy only for known question shapes, and qualify existing Progress presentation. Core regression checks pass; UI integration and manual acceptance remain pending.
