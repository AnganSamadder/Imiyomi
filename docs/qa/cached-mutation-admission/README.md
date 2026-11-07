# Cached admission preserves unresolved mutation evidence

Accepted base `2ba4761`, tested candidate `434fcac`, November 7, 2026. Execution used synthetic accounts, isolated storage and denied external transport.

## Behavior

Both account-runtime and AppContainer cached inspection now use one read-only preferences snapshot. Malformed mutation registries, non-Data Community journals and recognized orphan journals cannot become an empty pending-work count. Study-material journals retain their existing conservative rule: any retained value requires reconciliation.

Missing registered payloads remain allowed because registration precedes the first save. Current version-1 active Community archives and both historical dictionary formats are recognized. A valid empty journal permits cached reading; nonempty, quarantined, malformed, unsupported or identity-mismatched data refuses. Inspection never calls a store loader, repairs a value, deletes bytes or grants mutation access. Reply drafts remain separate.

The existing evaluator still requires correct account ownership, usable saved display data and no pending reviews or review mutations. Preview coverage remains bounded to 20 subjects. This change does not deliver the immutable offline generation, reset/restriction contract or expanded reference UI.

## Executed checks

- Original RED at `aa5c8e8`: two new Swift Testing methods failed with 14 issues in 0.064 seconds, wrapper exit 65. Through the actual AccountRuntime, warm malformed registries/non-Data Community payloads and corrupt orphan journals incorrectly retained stale cached eligibility. No app fix had been applied.
- Current-format RED at `b352747`: one method failed with four issues in 0.102 seconds, wrapper exit 65. It used the actual Community actor store to save and clear an attempt, then demonstrated false refusal of its valid empty archive, both registered and orphaned.
- Final `s06a-admission-candidate-04` at `434fcac`: 23 Swift Testing methods passed in 0.262 seconds, plus the current larger-text cached-recovery UI journey passed in 44.050 seconds. `Scripts/test.sh` exited 0 with minima 23/1, result validation, denied-transport checks and runtime-warning rejection intact.
- Unit selection includes all 12 CachedAccountStateTests and 11 AccountLessonBootstrapTests. It checks malformed metadata, orphan journals, missing/empty journals, draft preservation, real current-store save/clear, seven unresolved archive representations, cold retained-metadata checks, preserved saved display, cached recovery and replaced bootstrap ownership. New negative cases keep raw preferences or journal bytes unchanged and construct no lesson model.
- Added-line SwiftLint and adaptive-foreground checks passed across four changed Swift files. Two independent actual-diff reviews resolved the current-empty-archive finding and found no remaining actionable issue.

An earlier combined run passed 21 native methods but failed its legacy `LessonOwnerUITests` selection at the initial missing fixture-status control. It never opened Lessons or cached mode and is not a UI pass. That test expects the retired AccountFoundation root; the current app starts RootAppRuntime. Its source and failure evidence remain preserved. No skip list or isolation guard was weakened. Final UI evidence uses the existing current-root `RecoverySignOutUITests.testCachedReaderRequiresConfirmationAtLargerText` journey.

## Manual acceptance and limits

The current native pending-state fixture, in light appearance on the owned iPhone 17 Simulator, explains why cached entry is unavailable and disables Continue with Cached Data. Retry Sync returns to the same refusal. The device control session was closed without clearing app data.

![Pending work refuses cached entry](pending-refusal-light.png)

This manual fixture supplies the pending presentation state; it does not itself decode raw mutation storage. The AccountRuntime tests exercise the new storage inspection. Production AppContainer and the current production root binding were source-reviewed, not independently executed through a new storage-composition test. The current UI journey separately covers dark larger text, cached entry, cancelled sign-out and confirmed clearing of its own synthetic account.

This snapshot is not a transaction with concurrent external writers. Full cold pending-work coverage, published-generation isolation, reset/restriction invalidation, interrupted publication/rollback and expanded offline navigation remain subsequent work. No broad-suite, VoiceOver, orientation, performance or phone-installation claim is made here.
