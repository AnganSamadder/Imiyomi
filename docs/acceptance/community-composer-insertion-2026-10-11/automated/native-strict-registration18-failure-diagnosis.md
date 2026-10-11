# COMMUNITY-041 native18 construction trap — source/retained-result diagnosis

Inspected root HEAD 5d1fca06e499, 2026-10-11. Read-only existing result:
/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/community-composer-integrated-20261011/.local/results/community-composer-20261011/native-strict-registration18.xcresult.
No rerun, UI, shared source/test edit, production change, cleanup, commit or push.

## Technical Analysis

- Problem: strict root admission registers one process-local ledger per runID. These older contracts construct a second runtime in the same process with the same runID to simulate relaunch, without invoking the existing process-relaunch preparation hook. The duplicate-ledger precondition traps before reconstruction assertions.
- Solution proposed (root-owned, tests only): insert RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID) immediately before each of the three explicit second constructions. Do not change scenario, flags, helper defaults, registry precondition, deny-all, storage namespaces or assertions. Root can make this one hypothesis-driven correction and run the bounded batch once.

## Direct evidence versus inference

Retained test tree reports15 passed /3 failed: strict root and writable filter passed, six insertion and seven category methods passed. Failures are the topic-negative, editing-negative and reply-quarantine methods. This is a failed batch, not acceptance.

Filtered crash attachment for reply:
_assertionFailure → HermeticFixtureRootAdmissionRegistry.install (RootAppRuntime.swift:138) → RootAppRuntime.fixture (:1896) → RootAppRuntime.make (:1805) → makeFixtureContainer (test:4063) → communityReplyDraftQuarantineIsRootLaunchableAndHermetic (test:3784).
This is the second same-runID construction, not its first construction, not the helper's container downcast and not scenario-selector rejection.

Filtered crash attachment for editing:
same registry/install chain → verifyAcceptedEditingResponseLossReconcilesWithoutRedispatch (test:4041) → communityEditingNegativeAndAmbiguousContractsRemainHermetic (:3986).
Again this is the accepted-response-loss helper's second construction. Negative failure cases already precede this helper.

Topic result reports “Test crashed with signal trap.” It exposed no crash attachment in the test-details/activity queries. Source has the identical accepted-response-loss second construction at test:4006. The same duplicate-ledger cause for this third failure is strongly supported by that path, but its exact crashing frame was not independently recovered. Do not label all three crash stacks inspected.

## Exact strict guard / lifecycle

/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/community-composer-integrated-20261011/apps/ios/WaniKani/AppFlow/RootAppRuntime.swift:

- :134–151 registry stores ledgers by runID; install at:138 requires no existing ledger.
- :1893–1897 dedicated strict build creates and installs a ledger for every fixture root.
- :2720–2725 prepareFixtureProcessRelaunch validates the explicit runID and removes only the process-local registry entry.
- :2687–2716 disposeFixtureState also clears navigation and account/theme/script stores. **Do not use dispose here:** it destroys the persisted quarantine/receipt state these tests must restore.

/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/community-composer-integrated-20261011/apps/ios/WaniKaniTests/FixtureIsolation/RootFactoryScenarioIsolationTests.swift:

- :4058–4074 makeFixtureContainer defaults to .activeMidLevel and uses rootArguments plus extraArguments. It constructs through RootAppRuntime.make with production precondition refusal.
- :4103–4110 rootArguments supplies explicit FixtureAccount, FixtureAccountAuthenticated and FixtureAccountScenario. These inputs have admitted the first runtimes; the recovered crashes do not indicate missing/invalid selector admission.
- :4168 removeFixtureStores clears only account/theme defaults after methods finish. It does not release the ledger before a second construction.
- UUID-scoped runIDs make this a within-test same-process reconstruction collision, not an evidenced cross-test scenario collision.

## Minimal test-only correction proposal

Immediately before each named line, add the same existing API call:

```swift
RootAppRuntime.prepareFixtureProcessRelaunch(runID: runID)
```

1. :3784, before let reconstructed in communityReplyDraftQuarantineIsRootLaunchableAndHermetic().
2. :4006, before let relaunched in verifyAcceptedTopicResponseLossReconcilesWithoutRedispatch().
3. :4041, before let relaunched in verifyAcceptedEditingResponseLossReconcilesWithoutRedispatch().

Do not add it unconditionally inside makeFixtureContainer: that would conceal unintended duplicate-root admission across all tests. Do not change .activeMidLevel to .communityLoaded based on these traps; it is a separate input change and does not explain the recovered registry frames. Preserve existing .communityLoaded in writable-filter test, whose native result passed.

The hook simulates only the process-local part of relaunch; the old runtime/container objects remain in memory but should not be exercised after handoff. Existing tests use the rebuilt models afterward and compare persisted bytes/attempts, so the stored-state test intent remains intact.

## One bounded verification after root review

Keep all18 selectors/strict registration unchanged. Preserve failed bundle and complete log. Use a fresh result path for the correction; no overwrite/reset. Required outcomes: all18 actually execute, no construction trap, reply quarantine bytes survive reconstruction, accepted topic/edit receipts reconcile without redispatch, and strict root/filter/insertion/category neighbors remain passing. If a trap moves or new contract failure appears, stop and read that evidence; do not loosen production admission.

Checks performed: targeted source/helper/registry/lifecycle reads; read-only xcresulttool test tree/details/activity queries; raw existing crash objects piped through jq to emit only exception and triggered source frames (no full raw crash metadata or environment). One json-format attachment query failed because the attachment is raw crash JSON; subsequent raw filtered query succeeded. Topic attachment query returned none. No new test result claimed. Worker untracked category file, cleanup proposal and all root dirty/untracked evidence remain untouched.

