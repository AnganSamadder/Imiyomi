# Empty-queue seed admission before writes

October 6, 2026. Exact source base `5402dddd9863d422008cfcf024f431be7f961f1d`.
Branch `test/empty-queue-seed-admission` uses a new isolated worktree. The earlier
`feat/empty-queue-initial-seed` branch and helper commit `c8af64c7` are preserved.

## Boundary and two cases

One parameterized method calls the actual throwing
`UITestDashboardFixture.makeValidatedContainer` with legacy `.activeMidLevel`,
named `.emptyQueues`, ordinary fixture arguments and `FixtureSilentAudioAssetWriter`.
It supplies no substitute factory or future admission API.

Each execution uses a unique, initially empty synthetic account namespace:

1. Only unrelated synthetic Data, String and Date values, with no Lesson/Review
   keys and no account projection.
2. Only corrupt bytes at the existing confirmed-projection storage key.

Both must throw before any account-domain write. The method captures the entire
persistent domain before construction, then compares its key set and values with
`NSDictionary.isEqual`, plus the exact sentinel Data bytes. The comparison covers
non-Data values and detects newly added metadata, not just overwritten ledgers.
Cleanup uses the existing root disposal helper after assertions. No owner account,
production namespace, token or credential is involved.

The test records the thrown reason in test output when executed. It deliberately
does not reference a not-yet-implemented error enum or assert a static label. A
returned container records failure; a thrown error does not skip preservation
assertions. The explicit fixture isolation boundary also checks outbound attempts
and Lesson/Review mutation records. This is container admission evidence, not a
replacement for the separate complete root dependency-isolation contract.

## Source prediction and required root behavior

At the base revision, ordinary `.emptyQueues` remains a legacy composition.
`AppContainer.swift` clears selected queues, then reaches `seedPersistentScenario`,
Community recorder construction and study-material runtime construction without
checking this namespace for empty-account seed admission. Source therefore predicts
both cases return a container and add metadata instead of refusing unchanged.
This prediction is unexecuted. No failure reason or red test result is claimed.

Root must construct canonical initial values without reading restored values into
the pure transform. Before any scenario, Community or material metadata writer,
refuse a nonempty ambiguous namespace. A matching persisted seed revision 1 and
study profile restores the admitted envelope unchanged, without applying the seed
transform again. A genuinely fresh namespace must receive its admitted envelope
before the remaining constructor metadata writes. Root owns this guard, persisted
format, compatibility policy and all shared factories.

## Verification and integration limits

No Xcode, Swift build, test execution, Simulator, Computer Use or network job ran.
The new method has two parameter executions and remains uncompiled/unexecuted.
No implementation, existing test, project or persistence code changed. This does
not repeat the existing fresh-reader zero-due agreement contract.

Root must add `FixtureEmptyQueueSeedAdmissionTests.swift` to the explicit
`WaniKaniIntegrationTests` source list and select its suite in the strict fixture
scheme, regenerate, then schedule the baseline under the owned lane. Preserve
complete output, including the actual rejection reasons after implementation.
No UI, website or parity-verdict credit follows from these contracts. No push.

## Technical Analysis

Problem: a guard that checks selected Lesson/Review keys can mistake other stored
account data for a fresh namespace and write metadata before rejecting it.
Solution in this slice: two actual-constructor contracts enforce refusal and
full-domain preservation. Root admission repair remains separate.
