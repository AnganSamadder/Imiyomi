# First material-return repair: focused result

October 6, 2026, 20:52:36.460–20:53:55.187 UTC. Session49919 exited0.
Three methods/five executions passed, zero failed/skipped/expected failures:
same-engine actual-root studying/quizzing, held-refresh caller cancellation and
retirement, and failure/retry retaining the draft while rejecting removed Floor.
Source2cc73580 plus new-neighbor project registration, no later busy-check repair.
Same strict platform device67109/iOS26.0.1, guards and parallel-off setup as red.
[Exact summary](first-repair-summary.json), [tree](first-repair-tests.json),
[complete output](first-repair-build-test.log) were read fully by root.

A review concern predicted caller-cancel publication. It was not reproduced:
the explicit cancellation execution passed. Full source tracing confirms the
post-await `sessionIsActive` guard includes `!Task.isCancelled` in the awaiting
caller. No redundant cancellation change was made. A separate review concern
about return during a held answer retry remains open and receives its own
test-first checkpoint; this successful run does not cover that new boundary.

The invocation matches red.md except run/result/log names
`ground-material-route-entry-first-repair-20261006` and both suites selected:
`FixtureLessonMaterialRouteEntryTests` and `LessonMaterialRouteEntryTests`.
No manual Simulator acceptance, appearance/website parity or verdict promotion
follows from this run. The preserved QA647/PID20442 failure was not touched.

## Technical Analysis

Problem: the old route-return cache kept accepted Detail values stale.
Solution under test: refresh only visible personal material with existing owner,
generation and caller-cancellation guards; keep queue, session and draft intact.
The busy-answer retry boundary and committed-product manual repeat remain pending.
