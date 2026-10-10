# Active allowance: observed RED and bounded repair

Source `6ed7ed5c`, root execution 20110, exit 65. October 8, 2026,
04:00:06.326–04:00:55.210 UTC; observer 39.134 seconds. One method / one
execution failed, zero passes/skips/expected failures. Two repeated reads after
reconstruction failed at line 116 with actual allowance **13**, expected **14**.
The result insight calls these “2 runs”; the tree contains one method execution
with two failure messages, not two parameterized executions.

Root read the complete [log](executed-red/active-red01.log),
[summary](executed-red/summary.json) and [tree](executed-red/tests.json).
Only the [prepared contract](plan.md)'s named method ran under
WaniKaniIntegrationTests/StrictFixtureAudit, owned iPhone 17/iOS 26.0.1 Simulator
`67109B9F-D2FE-42FD-83E0-92AAE86306DD`, compatible DerivedData, serial/jobs 2,
signing disabled and deny-all. Run ID `active-allowance-red-20261008-0403`;
local result `.local/project-ops/active-allowance-restoration-20261008/active-red01.xcresult`.
No manual active-persona launch, live mutation, publishing or parity acceptance.

## Technical Analysis

Repair candidate: canonical activeMidLevel passes an in-memory assignment-ID/date
map to its fixture Lesson repository. Each allowance read merges accepted receipts
by identity before counting dates. Equal dates on different historical assignments
stay distinct. Other profiles, first-lessons behavior, diagnostic clock remapping,
receipt formats/corruption refusal/migration and account persistence are unchanged.
No receipt is rewritten by the merge. GREEN and manual acceptance remain pending.
