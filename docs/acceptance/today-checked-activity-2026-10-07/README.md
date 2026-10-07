# Today checked activity: executed Core repair

Result: RED executed three Swift Testing tests, **two failed / one passed** with two expectation issues, exit 1. After the repository change, the same byte-identical tests **all passed**, exit 0. This is Core repository evidence, not manual Today acceptance or full parity.

Branch: `fix/today-checked-activity-20261007`, based on prepared Progress commit `c97ff67f`.

- Test-first source: `100dc1d2` — new `DashboardLocalActivityRepositoryTests.swift` and acceptance plan.
- Fixed source: `2d5b5f93fb221485e089b150355c1ede4498d924` — only `DashboardRepository.swift` changed.
- [Acceptance, exact inventory meanings and risks](plan.md).
- [Complete RED output](red.log), read in full and copied byte-for-byte; SHA-256 `bad54b31813e88261f815ef3ea40d98bcbc73a966a47ac5b08e7ac843a2be880`.
- [Complete GREEN output](green.log), read in full and copied byte-for-byte; SHA-256 `eb3572bc329a54c5e7db43a60f72e036459cf45385fbef7893b9c4695b41a216`.

## Observed assertions

| Contract | Before | After |
| --- | --- | --- |
| `checkedReadFailurePropagates` | Returned a successful snapshot with Today 0 / Yesterday 0 instead of the injected checked-read error. | Propagated the exact `readUnavailable` error. |
| `missingCompletionDateDoesNotBecomeZero` | A committed retained row with a nil date silently disappeared into Today 0 / Yesterday 0. | Propagated `RetainedReviewActivityReadError.missingCompletionDate`. |
| `retainedCountsSurviveReconstructionWithoutPendingActivity` | Passed. | Passed unchanged: five synthetic accepted ID-zero responses are retained as distinct rows; inclusive current-calendar window yields Today 2 / Yesterday 1; an older event and a future event are excluded. Repository reconstruction gives the same snapshot; a prepared mutation stays unchanged and contributes no activity. |

The injected failure exercises the existing checked-read seam; the old implementation bypasses it. It is **not** an induced failure inside the old uninjectable `context.fetch`. The malformed-date case independently demonstrates a real stored row being dropped by the old aggregation. Reconstruction uses the same in-memory store, not a disk or process relaunch.

RED build: 26.98 seconds; XCTest wrapper start `2026-10-07 02:50:20.033` in the host's America/New_York timezone. GREEN build: 3.54 seconds; wrapper start `2026-10-07 02:50:39.382`. Swift Testing suite durations were 0.052 seconds and 0.040 seconds respectively. Testing Library 1085 reported `arm64e-apple-macos14.0`. The zero-test XCTest compatibility wrapper is not the result; the subsequent Swift Testing section supplies all three results.

## Execution isolation and reproducibility

Working directory:

```text
/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/today-checked-activity-20261007
```

Exact RED command; GREEN used the same command with the final output filename changed to `green.log`:

```sh
/usr/bin/sandbox-exec -p '(version 1) (allow default) (deny network*)' /usr/bin/env -u WANIKANI_NETWORK_DENY_ALL -u WANIKANI_UI_TESTING -u WANIKANI_UI_TEST_RUN_ID python3 scripts/probe-network-denial.py swift test --disable-sandbox --package-path .local/project-ops/today-checked-activity-20261007 --scratch-path .local/project-ops/today-checked-activity-20261007/.build --jobs 2 --filter DashboardLocalActivityRepositoryTests > .local/project-ops/today-checked-activity-20261007/red.log 2>&1
```

Both logs begin with OS permission denial `errno=1`, confirmed before Swift starts. Fixture environment selectors are unset only in this denied child. These production-component tests explicitly construct an in-memory `PersistenceManager` and `DashboardRepository`; they do not run in the app's fixture-root mode or weaken its construction guards. No authentication/Keychain, live store, singleton, token, API client, URLSession or network transport is constructed. The supplied summary dependency records a test failure and throws on any unexpected summary request. No such request occurred.

The ignored overlay has one local package dependency (`../../../apps/ios`, `WaniKaniCore` product), one test target, and a symlink to the exact new repository test source. Swift tools 6.0, language mode 5, macOS 14 minimum. No external package is fetched. The overlay and scratch paths are unique to this worker; at most two compile jobs ran.

- Test source SHA-256 before and after: `659f3d1b390e511c58cef0f8190904ce0f683dffcd3a5e49b43cb4a1429c192a`.
- Overlay manifest SHA-256: `fb03888ef8d2532cbf71dcf8f90eb2e2bf5f7c03042a646f1df7918437a65be1`.
- `git diff --check` and staged diff checks passed. No blanket suite, unrelated forecast tests, UI tests or Xcode build were run.

## Remaining gates and limits

Root must integrate and manually verify Today → review activity, initial/retained read error and retry, appearance, Dynamic Type, accessibility and the fresh official Helium comparison. Existing fixture refresh failures can demonstrate presentation retention but do not by themselves prove the production checked-store mechanism; these repository contracts cover that seam. No fresh website, Simulator, light/dark, Dynamic Type or VoiceOver evidence is claimed here.

The change preserves Calendar.current and inclusive previous-calendar-day-start through now aggregation. It does not settle the official previous-twenty-four-hour comparison semantics, recover complete website history, change retained-history wording, alter snapshot coverage fields or change navigation. All three scoped inventory items remain partial; no inventory/index was edited. Shared projection validation rejects malformed rows anywhere in retained history before filtering these days. Existing unchecked user/subject/assignment reads remain outside scope.

No live account mutation, credential access, browser/Simulator activity, push, canonical checkout change or parked-worktree change occurred.

## Technical Analysis

- **Problem:** Today used the legacy aggregate read that swallowed storage failures and skipped missing completion dates, making both look like successful zero activity.
- **Solution:** Aggregate the same date window from `fetchRetainedReviewActivityChecked()` and propagate its error. The accepted ID-zero count contract remains unchanged; two meaningful failing-before checks now pass. Product/manual acceptance is still pending.
