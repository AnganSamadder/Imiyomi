# Actual critical-account baseline: failed

Executed October 8, 2026, through the unchanged actual-root contract. Native source
is `784e61d3b4f7596eea987d8ea65733532e90e991`; registration/observation commit
`adcc6560`. Documentation commit `34091436` did not change product or tests.
`git diff --quiet adcc6560 -- apps/ios/WaniKani apps/ios/WaniKaniCore apps/ios/project.yml`
confirmed that boundary after the run.

Result: exit 65, one method/one failed execution, zero passed/skipped/expected
failures. Finish: `2026-10-08 01:04:39.955 UTC`; testing observer phase 36.767s.
The tree contains 42 assertion messages across initial/reconstructed roots and
their initial/refresh reads. A tool insight calling these “4 runs” refers to
repeated assertions inside this one method; it is not four test executions.

No shared account/profile is admitted. Room Detail has no statistic or per-question
accuracy. Progress uses assignment 20000/stage 5 while Detail uses 2301/stage 5;
the required shared identity is 2301/stage 2. Today/shared assignment inputs lack
Room. The repeated snapshot comparison fails after refresh; its full-sync time
changes from `2025-01-15 15:55:00 +0000` to `16:00:00 +0000`.
No guard/production trap/external-request assertion failed. That is scoped
automated isolation evidence, not manual or whole-factory acceptance.

## Exact execution

```sh
WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 \
WANIKANI_UI_TEST_RUN_ID=critical-account-coherence-red-20261008-0102 \
xcodebuild -project apps/ios/WaniKani.xcodeproj \
  -scheme WaniKani-StrictFixtureAudit -configuration StrictFixtureAudit \
  -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' \
  -derivedDataPath .local/project-ops/critical-account-coherence-20261008/DerivedData \
  -resultBundlePath .local/project-ops/critical-account-coherence-20261008/critical-red01.xcresult \
  -only-testing:'WaniKaniIntegrationTests/FixtureCriticalAccountCoherenceTests/criticalAccountSurvivesRefreshAndRootReconstruction()' \
  -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1 \
  -jobs 2 CODE_SIGNING_ALLOWED=NO -quiet test
```

Owned iPhone 17 Simulator, iOS 26.0.1/build 23A8464. A UUID namespace inside the
test is independent of the process guard run ID and is disposed by the test.
No owner account, live mutation, UI interaction, push or device erase ran.

## Retained output and limits

[Complete nine-line log](red01.log), [raw summary](summary.json) and
[raw test tree](tests.json) were generated with the standard xcresulttool readers,
which exited 0. The retained tree is byte-identical to the generated output.
Root read the complete log/summary, parsed the entire tree, inspected all 42
failure messages and checked the long snapshot comparison's freshness fields.
An initial combined raw rendering was truncated; the complete JSON is retained,
not represented as completely displayed. No test was weakened or native source
changed before this baseline.

`TODAY-011`, `PROGRESS-006` and `SUBJECT-037` remain partial. Post-fix execution,
manual Light/Dark/Accessibility Medium, VoiceOver and final official comparison
remain open. The [public Helium observation](../official-observation.md) proves
only its documented rendered scope, not an authenticated statistics UI.

## Technical Analysis

- Problem: ordinary critical selection still composes independent legacy readers.
- Next change: admit the declared read-only account and versioned owned statistics;
  preserve old payloads and refuse unsupported study mutations before writes.
