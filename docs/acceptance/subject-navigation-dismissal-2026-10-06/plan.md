# Explicit Subject/Search dismissal persistence

Date: 2026-10-06. Source base: `5e7ca106`. Inventory: SUBJECT-047, with
SUBJECT-042 and DISCOVERY-SUBJECT-001 as affected navigation neighbors.

Status: bounded coordinator repair and one lifecycle regression written;
**UNEXECUTED**. Root sheet wiring, project registration, automated execution and
manual verification remain with the integrator. This worker performed no Xcode,
Simulator, browser, network, live-account or push operation.

## Reported failure and source cause

QA supplied this sequence on the controlled `185aa487` build: Settings → Search
→ enter `room` → Search → Done → confirm Settings → terminate/relaunch the same
fixture namespace → Search `room` returns. This worker did not repeat that run.

The relevant source is unchanged at the inspected base. `RootAppView.swift:400`
only sets `presentedRoute = nil`. Search entry and query changes persist a
`SubjectNavigationRestorationState` through the coordinator. Account activation
loads that record, and the root's task at line 307 applies it; the Search branch
at line 648 presents the saved route. Dismissal therefore changes visible state
without changing the durable intent. Separate Search recovery keeps query/result
drafts and is not the cause of the unwanted sheet presentation.

## Safety facts and blast radius

1. A dismissal may clear only the current route for the admitted account and
   matching activation, state and explicit opening. It must not clear another
   account, a changed query/detail route, or a later identical-query reopening.
2. Route dismissal must retain account admission and independent Search,
   subject-material and study/reading drafts. Persisted navigation format and
   unsupported-future-version preservation must remain unchanged.

The only storage operation added is `SubjectNavigationRestorationStore.clear`
for the validated request's account scope. No recovery/material/study repository
is read, instantiated or cleared. The existing activation generation, sign-out
and suspension methods retain their semantics. The codec and its version remain
unchanged. The explicit-intent revision is in-memory only.

## API and root wiring contract

The coordinator now exposes:

```swift
func makeDismissalRequest(
    expectedState: SubjectNavigationRestorationState,
    activation: SubjectNavigationActivation
) -> SubjectNavigationDismissalRequest?

@discardableResult
func dismissPresentation(_ request: SubjectNavigationDismissalRequest) -> Bool
```

The request is opaque outside the defining file. It binds account activation,
expected state and the current explicit-intent revision. `receive`/`apply`
advances that revision even for an equal Search query; ordinary query/path
`update` does not. A successful dismissal clears only that account's saved route
and current state, then invalidates reuse of the request. It leaves the active
account scope and activation generation intact.

Root must route both Done and interactive subject-sheet dismissal through one
transition-aware path. Capture the request from the current coordinator state
and root activation when a presented Search/Subjects route transitions to nil,
then dismiss synchronously. Do not capture at initial presentation: query and
detail state can change before dismissal. A delayed callback must carry that
captured request, never manufacture a fresh request against newer navigation.
Do not use `onDisappear` (detail navigation also disappears) and do not call
`clearActiveAccount` or `suspendActiveAccount`. Other sheet families are unchanged.

## Focused regression and remaining verification

`SubjectNavigationDismissalTests.explicitDismissalSurvivesReconstructionWithoutClearingNewerNavigation`
uses the existing in-memory route store and real coordinator. Its one lifecycle
checks changed-state rejection, identical explicit reopen rejection, a valid
current dismissal, unchanged account-B detail bytes, empty route after same-store
coordinator reconstruction, explicit reopening, stale activation after suspension
and readmission, a fresh dismissal, and harmless request replay. It also checks
that valid dismissal preserves account admission.

The test was authored before the API implementation but neither red nor green
execution was permitted in this worker's lane. Only source/diff inspection was
performed; no passing test result is claimed. Root must register the new Swift
Testing file, run this focused test plus existing suspension/restoration neighbors,
and repeat QA's exact Done → Settings → relaunch sequence on a committed build.
Manual interactive dismissal and ordinary Search → detail → Back restoration are
necessary neighbors. Query/result and study/reading drafts must remain available
on explicit reopening; the in-memory navigation test alone does not prove that
root wiring or all independent draft stores behave correctly.

## Technical Analysis

Problem: the root dismissed a visible sheet without retiring its persisted route.
Solution: an account-, activation-, state- and intent-bound dismissal operation
clears that route while preserving admission and independent drafts. Root still
must wire the operation to actual sheet dismissal; this commit alone does not
resolve or verify the end-to-end defect.
