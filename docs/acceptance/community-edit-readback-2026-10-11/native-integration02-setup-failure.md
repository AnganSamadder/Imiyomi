# COMMUNITY-017 — native test setup failure, zero executions

October11 2026, approximately23:17–23:28 UTC (7:17–7:28 PM EDT). Source/evidence
HEAD2f16f541; no product delta since fd4. Existing strict scheme, owned device67109,
compatible DerivedData, jobs1/no parallel testing/no clean, fresh namespace
community017-native02-20261011-2318-01 and explicit UI_TESTING/NETWORK_DENY_ALL/run-ID
environment and run-ID build setting. Selected exactly seven projection, six
admission, three refresh and two actual root-factory methods.

Native02 exited65 before test execution. Compiler reports the sole new error at
CommunityEditingReadbackRefreshTests.swift:122: throwing `resolve` is called inside
the `#require` expansion without an inner `try`. The outside `try` does not handle
that generated throwing closure. This is a test setup failure, not behavior RED.
The result summary says result `unknown`, total/pass/fail/skip/expected0 and no
device configuration; this is not a successful zero-test run. Complete140-line
output, including the full long frontend command, was read. Existing redundant
require warnings in FixtureFirstLessonsAccountCoherenceTests remain unchanged.

Preserved: `native-integration02-failed-complete.log`,
`native-integration02-failed-summary.json`; raw bundle remains ignored at
`.local/results/community-edit-readback-20261011/native-integration02.xcresult`.
No install, actual test-host journey, manual result or source-contract pass is
inferred from this failed preparation. Storage stayed above the1.5GiB stop floor;
no cleanup or service/device reset.

One bounded test-only repair evaluates `try resolve(...)` into a local optional,
then uses `try #require(resolvedAdmission)`. Arguments, thrown errors, non-nil
requirement, model dependencies, guards, assertions and requested18 selectors
remain unchanged. No production/app source, project membership or broad warning
cleanup. The same18 rerun is pending; no GREEN claim until actual methods execute.

Technical Analysis: missing error propagation inside the macro blocks native test
compilation. Separate explicit throwing admission evaluation preserves the exact
setup contract while avoiding a generated non-throwing expression closure.
