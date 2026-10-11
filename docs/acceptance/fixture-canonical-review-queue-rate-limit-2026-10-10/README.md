# Ordinary Review queue-start cooldown

REVIEW-029/030, sourcea721ec38, October10,2026. Actual-root focused RED compiled
and executed exactly one method once, failing at the required ordinary canonical
study profile: `container.studyProfile` is nil. No queue load/answer/submission
occurred after that throwing requirement. Exit65 is a meaningful behavior failure,
not a compiler failure. Complete15-line quiet log and full summary/test tree were
read. Two existing first-Lessons macro warnings are retained, not repaired here.

Owned iPhone17/iOS26.0.1/build23A8464,67109B9F-D2FE-42FD-83E0-92AAE86306DD,
strict fixture scheme with explicit Debug configuration, serial jobs2, compatible
critical-account DerivedData. The Debug override does not compile the strict
all-root admission test; do not infer that proof from RED/GREEN naming.
Host namespace canonical-review-queue-429-host-20261010 with UI-testing/deny-all
guards and SIMCTL_CHILD counterparts enabled. The test uses its own UUID account
namespace and normal test-owned teardown; no prior manual namespace was reset.
No manual, visual, live rate-limit or whole-requirement acceptance is claimed.

The intended bounded journey and safety limits remain in the
[written acceptance plan](../fixture-canonical-review-queue-rate-limit-2026-10-08/plan.md).
Next implementation must consume the initial queue failure once in separately
validated fixture state, keep the fixed study timestamp separate from operational
retry time, and refuse missing/corrupt restored state before constructor writes.

## Technical Analysis

Ordinary `rateLimited` currently selects a diagnostic one-item account with no
shared profile/projection. The actual-root clock and queue-attempt seams now make
the intended twelve-item journey executable without sleeps or replacement VMs.
The RED establishes admission as the first observed gap; later journey checks
remain unexecuted until implementation.

Source3b24d0db adds ordinary canonical admission and a versioned queue-failure
marker bound to profile/revision, separate from the account envelope and
ReviewSession. Fresh empty admission encodes both records before one domain write;
restoration validates both before constructor metadata writers. Missing/corrupt
or mismatched marker refuses without backfill. Consumption serializes reread and
false→true under the existing same-process admission lock and writes only the
marker key. Default-false opt-in preserves other fixture paths. No crash-atomic
disk transaction, cross-process lock or concurrent-VM global deadline is claimed.
The ordinary cold-start test passed on this implementation: one method/one
execution, zero failures/skips/expected failures. UTC20:05:18.843–20:06:54.344,
exit0; complete13-line quiet log, summary and test tree were read. See
[GREEN log](green01.log), [summary](green01-summary.json), [tree](green01-tests.json).
Real injected-clock retries at T/T+2 issue no queue request; reconstruction at
T+2 retains T+3; retry at T+3 loads all twelve declared pairs, clears cooldown,
and another root does not re-arm429. Today/Progress/account/history/freshness
remain unchanged, no answer/accepted submission/pending Review mutation/external
request or production construction. These are focused automated results, not
manual/visual/live/whole-parity acceptance. Marker refusal/concurrency and relevant
neighbor checks are registered next; no outcomes are assigned before execution.

At source857f5518, first neighboring run exits0: ten methods/seventeen executions
passed, zero failures/skips/expected failures; complete7-line log/summary/tree
read. Marker missing/corrupt/revision mismatch refuses with the entire domain
unchanged; two same-process actual repositories consume one429 and one12-item
queue, with no account mutation. Legacy relationship probes, empty-admission
refusal, workload identities, Review refusal/retry and accepted-response-loss
neighbors passed. However the intended strict all-root isolation method is
absent, not passed: explicit Debug excludes its STRICT_FIXTURE_AUDIT block.
One targeted correction reruns the same selection with existing StrictFixtureAudit
configuration. No source/assertion or test selection is weakened; outcome pending.

Corrected StrictFixtureAudit run on857f5518 exits0: eleven methods/eighteen
executions passed, zero failures/skips/expected failures. UTC20:12:57.274–20:14:24.280,
complete29-line quiet log, summary and test tree read; generated stale-signature
notes and the two existing macro warnings are retained. See
[strict log](strict02.log), [summary](strict02-summary.json), [tree](strict02-tests.json).
The previously absent actual-root isolation method now executes and passes:
every typed fixture factory constructed/exercised, zero real credential reads,
empty production dependencies/unexpected requests, no policy violation marker.
All ten previously executed neighbor methods also pass in the strict configuration.
This is one targeted configuration correction, not a full-suite or manual pass.

One independent read-only source/test review of449..857 was CLEAR. No worker
runtime or manual witness is implied. Manual/appearance/official comparison
remain open; whole REVIEW-029/030 remain partial.

## Manual startup blocker — before repair

Candidatee530/strict857, product3b24, installed dylib
66ea223a50c6ca8ca66ed748faadb99a9f908ec762ae163a0f9108529e3764b1. Owned67109,
fresh ordinary rateLimited namespace canonical-review-queue-429-manual-20261010-2016,
Light/Default, PID57846 with actual argv/three guards checked before inputs.
The retained Simulator Features menu was dismissed through its exposed Cancel
action, not by claiming the earlier Escape worked. The app shows Sync Failed,
the full rate-limit explanation, Retry Sync and read-only cached-data choice.
One actual Retry Sync returns the same failure; no cached continuation/sign-out
was activated. [Initial PNG](REVIEW-029-00-startup-rate-limit-light-default.png),
[after-retry PNG](REVIEW-029-01-startup-retry-still-failed-light-default.png).
This is related AUTH-007/008 startup evidence and a REVIEW-029 route blocker,
not a queue-error/retry pass. No Review action, answer or mutation was possible.
Guarded owned termination preserves this namespace; no reset or reseed.

Source inspection finds scenario.bootstrapBehavior always throws429 on every
bootstrap, masking the newly admitted queue-fault journey. Add actual bootstrap
exercise to each ordinary root in the existing focused regression before fixing
that stage distinction. The new assertion failed at actual bootstrap on18c85677:
one method/one execution, exit65, no skips/expected failures, UTC20:19:07.933–
20:19:26.399. Exact failure: `Caught error: Rate limited. Try again in 3 seconds.`
Complete9-line quiet log, summary and tree read. See [startup RED](startup-red01.log),
[summary](startup-red01-summary.json), [tree](startup-red01-tests.json). Prior passes
retain their old, factory-direct scope and are not redefined as startup proof.

Fresh post-implementation read-only Helium at about20:16UTC reached
https://docs.api.wanikani.com/#rate-limit then redirected to
https://docs.api.wanikani.com/20170710/#rate-limit, title Rate Limit – WaniKani API
Reference, but settled body blank/chrome-only AX. No reload, settings repair,
owner window or live429 request; no rendered contract/UI comparison credit.
Native CUA has no documented durable screenshot-file export here. Live mutation
and live rate limiting are intentionally not induced; not live-verified.

## Startup repair and current bounded result

Product45e1375f supplies a ready bootstrap only for the validated canonical
`rateLimited` study profile. The initializer override defaults to nil, applies
only after the verified-token hold branch, and leaves legacy/authentication
selectors and production bootstrap unchanged. One independent review of the
new startup delta was CLEAR; the earlier marker review was not repeated.

Actual StrictFixtureAudit startup-green01 exits0: four methods/six executions
passed, zero failures/skips/expected failures, UTC20:23:41.357–20:24:12.649.
Complete7-line quiet log, summary and tree read. [Log](startup-green01.log),
[summary](startup-green01-summary.json), [tree](startup-green01-tests.json).
The actual-bootstrap journey now passes through all three root reconstructions;
the separate legacy root still throws429/3 before any queue request. Marker
refusal (three cases) and same-process one-shot consumption also pass. This
focused result does not replace the prior eleven-method strict isolation result
or imply a fresh full-suite run.

The installed and built strict dylibs both hash to
`52bf6d8b714b0a3be807017949721409f0554e1030bb3a09cda59bc19635ed40`.
Manual same-namespace launch59896 reaches Reviews directly (the scenario's
initial route), not Today first. It shows the eligible queue retry; one actual
Retry tap opens 部/Kanji Meaning with24 questions left and blank answer.
Tapping the field shows a caret but no software keyboard. Dark/Default remains
readable. Guarded termination/relaunch60305 with Accessibility Medium restores
the same blank24-question session without rearming429; Dark then Light layouts
fit. No answer or submission occurred. See the [per-state manual log](manual-test-log.md).

The short disabled-cooldown window was not witnessed manually; only the
injected-clock regression verifies it. The full Today3/12→Reviews→Today journey
remains unverified: a fresh visible Today-tab coordinate click failed with
`Computer Use server error -10005: noWindowsAvailable`. It was not retried or
claimed as navigation. No spoken VoiceOver, software-keyboard resizing, landscape,
quantitative contrast or measured touch-target pass. Owned termination preserved
the manual account and all earlier namespaces.

Post-repair Helium observation at about20:26UTC still shows the redirected public
Rate Limit URL/title and a uniform blank body, not rendered contract content.
No owner-account mutation, login or live429 induction. No official-to-native
content/visual match is established. Whole REVIEW-029/030 stay partial; the
unavailable comparison and manual controls are explicit blocked-verification
checks, not exclusions or complete requirements.
