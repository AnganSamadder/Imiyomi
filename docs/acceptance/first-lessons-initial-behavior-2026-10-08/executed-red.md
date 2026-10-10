# Observed missing first-lessons behavior

Source `f7c08993`, October 8, 2026. Root run 44224 returned exit 65.
Result: **six methods / nine executions**; three methods / six executions failed,
three methods / three executions passed; zero skipped/expected failures.
Start 03:04:03.182 UTC, finish 03:06:20.638 UTC; testing observer 36.398 seconds.
Root read the complete [nine-line log](executed-red/initial-red02.log),
[summary](executed-red/summary.json) and [test tree](executed-red/tests.json).
Exact raw artifacts remain immutable; this is behavior RED, not a full-suite run.

| Method | Executions / result | Actual behavior |
| --- | --- | --- |
| HermeticFirstLessonsInitialAccountSeedTests/test_make_finiteStudyDate_declaresOnlyTheLocalInitialLessonCohort(seconds:) | 2 failed | Both dates throw initialSeedUnavailable before cohort assertions. |
| HermeticFirstLessonsInitialAccountSeedTests/test_make_nonfiniteStudyDate_rejectsWithTheNamedInputError(seconds:) | 3 failed | NaN and both infinities throw initialSeedUnavailable instead of invalidStudyDate. |
| FixtureFirstLessonsAccountCoherenceTests/firstLessonsAccountSurvivesRefreshAndRootReconstruction() | 1 failed | Throwing preflight returns unknownValue for the unsupported additive selector; no fatal-error root or reader proof is reached. |
| FixtureNewUserAccountCoherenceTests/test_newUser_legacyNamespace_refusesAdmissionWithoutRewritingData() | 1 passed | Existing namespace protection remains intact. |
| FixtureNewUserAccountCoherenceTests/test_newUser_noWorkFixture_readersShareAccountThroughRefreshAndRestoration() | 1 passed | Existing no-work persona remains coherent through reads/reconstruction. |
| RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph() | 1 passed | Existing active-mid-level actual root constructs/exercises every typed feature factory without real credentials/production dependencies/unexpected outbound requests. Not first-lessons root admission. |

Same exact command/selectors as [the compiler attempt](../first-lessons-readers-2026-10-08/compile-before.md),
with run ID `first-lessons-initial-red-20261008-0305` and result path
`.local/project-ops/first-lessons-initial-20261008/initial-red02.xcresult`.
Owned iPhone 17/67109B9F-D2FE-42FD-83E0-92AAE86306DD, iOS 26.0.1/build 23A8464,
strict configuration, reused compatible DerivedData, serial destination/jobs 2,
signing disabled. Root alone ran the job. No manual UI or live website action
occurred during this run. The original compiler failure is retained separately;
its unmodified raw log ends with a blank line, which diff-check flagged. That
artifact was not edited into a clean-looking log.

Approval now covers the worker's pure initial seed only, with unchanged contracts.
Root still owns selector/admission/shared readers/persistence/project integration.
Local IDs/display order/accepted names are synthetic policies, not official API
identities/content/initial lesson order. No native Lesson or appearance/VoiceOver
pass, account mutation result, whole inventory verdict, exclusion or completion
is established. First-lessons implementation and manual acceptance remain pending.

## Technical Analysis

- Problem: both pure seed construction and the additive actual-root selector are
  missing; the executable contracts fail for those exact reasons.
- Next change: implement the small pure seed, then versioned root admission and
  shared readers without remapping no-work newUser or fabricating history/freshness.
