# First attempt — compilation failure, not behavioral RED

Product baseline4ea94d0b/document checkpointa5291e6a plus the two uncommitted regression methods. Native job78967 exited65. Actual build interval `2026-10-13T11:39:52.767Z`–`2026-10-13T11:40:30.858Z`; build failed and tests were canceled before execution. Two build issues are reported: one Swift compiler error and the cancellation, not two product failures.

At test line390, `try #require(FixtureScriptLaunchSelection.resolve(...))` did not handle the throwing call inside the macro. Root read the entire raw frontend command/error output and build-results JSON. The test-only correction evaluates `resolvedSelection` with `try` before requiring its optional value. Assertions, fixture inputs and product behavior were unchanged. No intended failing-before or pass credit belongs to this attempt.

Owned FF33, StrictFixtureAudit, compatible root DD, only the two exact new method selectors, no parallel native jobs/GUI/production account access. Unique result `.local/results/subject-adjacent-scripted-active-red-20261013-01.xcresult`. Original full output and result JSON are retained. The one targeted rerun has its own `../red-02/` boundary.
