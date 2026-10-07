# Held answer retry: executed route-return failure

October6,2026,20:54:40.074–20:55:32.375UTC. Session64909 exit65.
Exactly one selected method executed and failed with three recorded issues:
route return supplied no authoritative empty material, the old held Floor read
later published, and grading did not reject the removed synonym. The retained
subject/draft/session assertions executed without reported issues. Sourcec2af49b1,
VMf4103a3af34c10fde00a880c9ee6fd299280e710 and neighbor test
68ec1021849904ef8e64903ce5421980c8c77908. This is an in-process controlled read,
not live mutation or manual UI proof.

Root fully read [summary](busy-red-summary.json), [tree](busy-red-tests.json)
and [complete output](busy-red-build-test.log). Same strict67109/iOS26.0.1,
guards and parallel-off setup. Invocation matches red.md except run/result/log
`ground-material-busy-retry-red-20261006` and exact sole selector
`WaniKaniIntegrationTests/LessonMaterialRouteEntryTests/routeReturnDuringHeldAnswerRetryCannotGradeRemovedSynonym()`.
QA647/PID20442 and all old fixture namespaces were untouched.

## Technical Analysis

Problem: returning while answer checking is busy drops the refresh and permits
the old lookup result to grade. The separate proposed correction allows only
this material refresh to replace the obsolete read; the answer owner/draft and
session remain intact. Red/green acceptance and native direct return are separate
gates. No cancellation revision, whole-item promotion or parity completion.
