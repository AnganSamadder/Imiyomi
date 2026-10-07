# Committed retained history isolation

Retained activity now reads saved account-store facts through a fresh `ModelContext` with autosave disabled. Unsaved inserts and edits in the account write context do not enter Progress history. The read leaves those pending changes intact and sees them after a later successful save.

The source/test repair is `78c3b4bb`, based on `c97ff67f`. `PersistenceManager.swift` at that baseline is byte-identical to root integration `f5f0f2f6`, Git blob `c506d77c1de6a3c60c24e818e962a07b10c20f8c`. Only the checked retained-history read and a new focused test file changed. No schema, save/journal behavior, rollback, shared project, root composition, UI, Today implementation or evidence index changed.

## Failure and safety facts

`saveSubmittedReview` inserts a row before saving. A save error can leave that row pending in the existing context. The old checked read fetched through the same context, so an unsaved row became apparent activity. Pending edits to an already saved row also leaked through its context-local object identity.

`fetchRetainedReviewActivityChecked()` now creates a separate context on the same account-owned container, disables autosave, fetches through the existing checked injection, and immediately projects immutable values. It neither saves nor rolls back the original context. Storage failures and malformed committed-row errors still propagate. This is read isolation, not recovery or reconciliation of a failed writer.

The three regressions establish two safety facts. Only successfully saved facts contribute to retained activity, and reading history does not discard or commit pending writer state. The tests prove both the dirty state before the read and its preservation afterward, then deliberately save to prove subsequent visibility. Those synthetic saves are test steps, not a new production retry policy.

The checked API feeds production Progress. Root's `f5f0f2f6` Dashboard source also calls it, so the isolated read applies there after integration. This consumer relationship was inspected in source; no Today or UI runtime acceptance is claimed. The legacy unchecked `fetchDailyReviewCounts` is unchanged.

## Executed RED and GREEN

The same `ProgressCommittedHistoryTests.swift` source ran before and after the repair. Its SHA-256 is `6e08bcf19509a2f27e6bbe77082553099e3b68a5e8694035a713e2b4b4fc511b`, Git blob `614e873c6fd1dff4a861b0b4fd1016a8e2a6bce0`.

| Check | Result and complete output |
| --- | --- |
| Before repair | [RED log](red.log), exit 1, three Swift Testing declarations failed with three expectation issues. Dirty-state and failed-save preconditions passed. |
| After repair | [GREEN log](green.log), exit 0, the same three declarations passed. |
| Nearby retained activity, snapshot and mutation boundaries | [Neighboring GREEN log](neighboring-green.log), exit 0, six XCTest tests plus 20 Swift Testing declarations in three suites passed. The Swift Testing declarations represent 25 cases. |

The failing checks were the unsaved-insert empty-history assertion, the failed-save committed-history equality assertion, and the pending-edit committed-fact equality assertion. They failed on behavior, not compilation, setup, transport or a constructor guard. The XCTest wrapper reports zero focused tests; the Swift Testing section supplies the three actual contracts. Nearby XCTest snapshot tests really executed six cases.

The preserved hashes are RED `d414a0944f5164b0d78e17ee67e6617671a50a176a73f03127fdd748ed7d0a12`, GREEN `70c35ee5c2590fdd5fc796c8e352a1b4263e47275acca9815e33c01a084371bf`, and neighboring GREEN `4cdb987d575af25db1762dc3c226832cd2f16bec309437af71df01fdc877b210`. The authored [summary](summary.json) is not a generated test result bundle.

## Invocation and limits

The existing ignored local SwiftPM overlay uses the local `WaniKaniCore` package and symlinks to the actual focused test sources. No network dependency was added. Every invocation first confirmed OS network permission denial with `errno=1`; fixture selectors were removed only in that denied child. All stores are in-memory synthetic account stores. No live account, credentials, Xcode, Simulator, Helium or push was used.

Exact RED invocation in `/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/publish-progress-local-activity-20261007`:

```sh
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' /usr/bin/env -u WANIKANI_NETWORK_DENY_ALL -u WANIKANI_UI_TESTING -u WANIKANI_UI_TEST_RUN_ID python3 scripts/probe-network-denial.py swift test --disable-sandbox --package-path .local/project-ops/progress-local-activity-core-20261007 --scratch-path .local/project-ops/progress-local-activity-core-20261007/.build --jobs 2 --filter ProgressCommittedHistoryTests > .local/project-ops/progress-local-activity-core-20261007/committed-history-red.log 2>&1
```

GREEN used the identical invocation with output `committed-history-green.log`. The neighboring invocation used filter `'ProgressCommittedHistoryTests|ProgressLocalActivityRepositoryTests|ProgressSnapshotTests|ReviewMutationRepositoryTests'` and output `committed-history-neighboring-green.log`. Logs report Testing Library 1085 and target `arm64e-apple-macos14.0`.

This gate proves the in-memory SwiftData boundary on the installed macOS runtime. It does not prove disk/process restoration, iOS rendered behavior or complete website history. Root owns project regeneration and any iOS integration check. Complete history/accuracy coverage and prior UI/manual gates remain qualified as before; no inventory verdict changed.

## Technical Analysis

- **Problem:** A checked read on the write context treated pending inserts and edits as committed review history after a failed save.
- **Solution:** Use a fresh same-account read context with autosave disabled, preserving pending writer work while projecting only saved facts. Three executed regressions changed from RED to GREEN, and nearby boundaries remain GREEN.
