# Synthetic submission recovery

Actual manual Computer Use in owned Simulator67109, iPhone17/iOS26.0.1/23A8464, portrait, Light/default; sourcef8bb9409/debugdc1fd906 (full identity in `manual-wrap-failure-log.md`). October12 2026, 02:08–02:12 UTC. No automated interaction or production dependencies/live mutation. Exact original export dates/hashes in `screenshot-manifest-submission.tsv`.

SF: namespace `review-preview-submission-manual-20261012-04`, explicit `submissionFailsOnce` + `-FixtureReviewReconciliationNotAccepted`, PID91795→92074. Initial actual queue has12kanji/24questions, not one vocabulary or mixed preview. RL: namespace `review-preview-response-loss-manual-20261012-05`, explicit `submissionResponseLostOnce`, one Speech radical, PID92337→92498. Same binary and exact selectors retained across each cold launch; named UI-testing/deny-all/run-ID markers independently checked after restoration. Stores preserved.

| ID / case | Exact interaction | Expected / observed | Capture / verdict |
| --- | --- | --- | --- |
| REVIEW-029 SF00 | Part typed→Submit(379,1449)→Next(453,845); native bu→ブ→Submit→Next. | Correct pair reduces24→22 unanswered sides. Submission fails; “status needs confirmation” stores answers/time and offers Check Status, no Retry Submission. | sf00; fixture pass |
| REVIEW-029 SF01 | Terminate/relaunch only owned app, same namespace/flags, inspect actual screen. | Same Part Reading uncertain state, no spontaneous new prompt/repost action. | sf01; fixture restoration pass |
| REVIEW-029 SF02 | Touch Check Status(379,922). | Declared local fixture confirms not accepted; only then Retry Submission appears. This authoritative fixture outcome is not available in current production reconciliation. | sf02; fixture pass |
| REVIEW-029 SF03 | Touch Retry Submission(378,894); inspect settled result. | Advances to Roof Meaning, remaining22. No regrading of Part. This screen is not request-payload/count evidence; byte stability/idempotency remain separately protected by component contracts. | sf03; fixture pass |
| REVIEW-029 RL00 | Fresh response-loss namespace; Speech→Submit→Next. | Zero unanswered questions but uncertain status: fixture accepted the review and intentionally lost response. Only Check Status available. | rl00; fixture pass |
| REVIEW-029 RL01 | Cold same-store relaunch; inspect retained uncertain screen; touch Check Status(379,922). | Uncertainty survives; resolved accepted result exposes Finish on Device rather than a remote retry. Shared production-style caption says “WaniKani accepted”; in this case that means synthetic fixture acceptance, not a live response. | rl01; fixture pass |
| REVIEW-029 RL02 | Touch Finish on Device(379,894). | Completion1Answers/1Correct/0Incorrect/1Item. No resubmission control was used. Exact no-repost/payload rules have independent automated evidence, not inferred merely from this screenshot. | rl02; fixture pass |

No official error/transient/live graded page was generated. Public Helium guide/API references are retained in `acceptance.md` and recovery packets; prohibited live submissions were intentionally not performed. This log does not mark whole REVIEW-029 or full parity verified. Production unknown reconciliation, general accessibility, layout/scroll limits and owner-preview handoff remain explicit.

## Technical Analysis

These cases check different recovery branches: confirmed non-acceptance permits the frozen retry; confirmed acceptance permits only local finalization. Both survive process interruption. The synthetic resolver can provide outcomes the current production repository cannot; its success must not be presented as production reconciliation support.
