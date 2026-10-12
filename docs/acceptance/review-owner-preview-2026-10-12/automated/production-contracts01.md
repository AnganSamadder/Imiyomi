# Current production-component contracts

Source during compilation: `e8325a3b`; acceptance-only HEAD during execution: `d177bd30`. The production/test bytes are unchanged between those commits. Original checked-fetch source: `56141010`. October 12, 2026: the logged XCTest interval is 00:57:51.694–00:57:51.754 UTC; the following Swift Testing run reports 0.407 seconds without absolute start/end timestamps. macOS `arm64e-apple-macos14.0`, Testing Library 1085. Exit 0; build 132.14 seconds. Complete output is preserved in `production-contracts01-complete.log`, including existing deprecation warnings and exact trailing whitespace. SHA-256 `c953219f3acae3e7ce226ef40ae62d38980e6f804e3cbe65fe95cbb6e663af4d`. Root read all 703 lines.

Thirteen distinct methods/executions passed: five XCTest and eight Swift Testing, zero failures. No UI/XCUITest, manual interaction, clean full suite, live submission, disk/process relaunch or production root construction is claimed.

| Suite | Actual executed methods |
| --- | --- |
| NetworkClientTests (2) | test_request_rateLimited_throwsRateLimitedError; test_request_rateLimitedWithRateLimitReset_usesEpochCooldownAheadOfLegacyFallback |
| ReviewSubmissionAPITests (1) | test_submitReview_sendsCorrectPOSTBody |
| WaniKaniAPITests (2) | test_request_includesAuthorizationHeader; test_request_includesWaniKaniRevisionHeader |
| ReviewQueueReadPreservationTests (1) | assignmentReadFailurePropagatesWithoutChangingRecovery |
| ReviewMutationRepositoryTests (5) | preparedMutationPersistsByteStablePayloadBeforeTransport; ambiguousSubmissionRequiresReadOnlyReconciliationAcrossRelaunch; rateLimitPersistsRetryDeadlineAndRetriesFrozenPayloadOnceEligible; acceptedMarkerWriteFailureRetriesOnlyLocalJournalAndFinalization; acceptedSubmissionFinalizesWithoutLeavingRetryableWork |
| ReviewAnswerPersistenceRepositoryTests (2) | persistsFinalAnswerAndFeedbackSessionAtomically; dirtyContextFailsBeforeAnswerMutation |

The fresh ignored SwiftPM overlay links eight current root test/helper files and depends on current `apps/ios`. It does not reuse historical test symlinks or infer results from the native scheme that skips these suites. Production components use injected in-memory persistence and synthetic mock transport. The invocation first confirms OS-level network permission denial (`errno=1`) before removing application fixture selectors inside the denied child. No token provider, Keychain, owner account/store or live endpoint is used.

Exact invocation from the current root Review tree:

```sh
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' /usr/bin/env -u WANIKANI_NETWORK_DENY_ALL -u WANIKANI_UI_TESTING -u WANIKANI_UI_TEST_RUN_ID python3 scripts/probe-network-denial.py swift test --disable-sandbox --package-path .local/project-ops/review-production-contracts-20261012 --scratch-path .local/project-ops/review-production-contracts-20261012/.build --jobs 1 --filter 'ReviewQueueReadPreservationTests|ReviewMutationRepositoryTests/(preparedMutationPersistsByteStablePayloadBeforeTransport|ambiguousSubmissionRequiresReadOnlyReconciliationAcrossRelaunch|rateLimitPersistsRetryDeadlineAndRetriesFrozenPayloadOnceEligible|acceptedMarkerWriteFailureRetriesOnlyLocalJournalAndFinalization|acceptedSubmissionFinalizesWithoutLeavingRetryableWork)|ReviewAnswerPersistenceRepositoryTests/(persistsFinalAnswerAndFeedbackSessionAtomically|dirtyContextFailsBeforeAnswerMutation)|ReviewSubmissionAPITests/test_submitReview_sendsCorrectPOSTBody|WaniKaniAPITests/(test_request_includesAuthorizationHeader|test_request_includesWaniKaniRevisionHeader)|NetworkClientTests/(test_request_rateLimited_throwsRateLimitedError|test_request_rateLimitedWithRateLimitReset_usesEpochCooldownAheadOfLegacyFallback)'
```

No executed failing-before run was made for the checked-fetch change; the old source's unchecked empty fallback is source evidence only. This current passing preservation contract is not a manufactured RED or an end-to-end production network session. API mocks and repository mocks stop at different injected boundaries. Actual production factory wiring is traced separately; uncertain production reconciliation still returns unknown. Live mutation is intentionally not performed.

## Technical Analysis

Checked assignment reads now fail visibly without pruning recovery as a false empty queue. The regression demonstrates exact pending/active/session preservation and a subsequent successful read with no submission. Neighboring contracts protect frozen payloads, deadline retries, uncertainty locks and local-only accepted recovery. They support the upcoming manual preview journey; they do not replace it.
