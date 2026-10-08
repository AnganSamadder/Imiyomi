# Initial reader GREEN; Lesson refusal presentation RED

Executed October 8, 2026, on native `af9a63244ba9d51f028d88f737b0eabf6fec397d`,
registration HEAD `67eb4102`. Source/tests remained unchanged during the run.
Exit 65; finish `2026-10-08 01:14:52.557 UTC`, observer testing phase 33.817s.
Four methods/five executions: three methods/four executions passed; one method
failed. Zero skipped/expected failures. Device execution count differs from the
summary's method count because the admission method has two parameters.

The original reader contract now passes unchanged: Room's full statistic,
assignment 2301/stage 2, Today/Progress agreement, refresh and root reconstruction.
Both missing/unsupported critical payload cases and the active legacy-absence
compatibility case pass, including full-domain/exact-byte preservation.

The new actual-root refusal method fails with four Lesson presentation assertions:
failed-state reason, queue-card reason, unavailable Retry and disallowed Retry.
They show the generic “couldn’t load lessons” presentation, not the localized
initial-statistics-only restriction. Review reason, all five direct typed refusal
calls, raw envelope/account/recovery preservation and reconstruction assertions
had no failures. This is not rendered or manual proof of any control.

## Execution and output

Use the [baseline command](../executed-red/README.md#exact-execution) with these
changed guard/output selections; scheme/configuration, owned destination,
DerivedData, serial scheduling/jobs 2 and signing option stayed the same:

```text
WANIKANI_UI_TEST_RUN_ID=critical-read-admission-refusal-20261008-0113
-resultBundlePath .local/project-ops/critical-account-coherence-20261008/critical-refusal-red02.xcresult
-only-testing:WaniKaniIntegrationTests/FixtureCriticalAccountCoherenceTests/criticalAccountSurvivesRefreshAndRootReconstruction()
-only-testing:WaniKaniIntegrationTests/FixtureCriticalStatisticsAdmissionTests
-only-testing:WaniKaniIntegrationTests/FixtureCriticalStudyRefusalTests/criticalStudyRefusesBeforeAcceptanceAndPublication()
```

[Nine-line log](red02.log), [raw summary](summary.json), [raw tree](tests.json).
Root read all nine/52/122 lines, including all four failure messages and both
parameter outcomes. Standard xcresulttool readers exited 0; retained tree is
byte-identical to generated output. No weaker expectation or presentation change
preceded this new RED. The older 42-assertion read baseline remains separate.

No live account mutation, manual input, website action, push or erase occurred.
Whole IDs `TODAY-011`, `PROGRESS-006`, `SUBJECT-037` remain partial. The critical
persona is intentionally read-only; study-capable lifetime publication, manual
Light/Dark/Accessibility Medium/VoiceOver and final visual comparison remain open.

## Technical Analysis

- Problem: Lesson's non-network fallback hides a supported permanent refusal.
- Next fix: carry an explicit safe unavailable reason into the queue card, disable
  Retry and make its accessibility hint explain that same restriction.
