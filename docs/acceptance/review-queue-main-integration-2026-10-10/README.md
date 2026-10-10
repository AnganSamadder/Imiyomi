# Review queue recovery on published main — partial

Base `1858b0cb3d5cda93c5cd93daf563b0c803bf1a80` (first-Lessons PR146).
Product `4c77a5df4f6a9a259277ae0c362bc4fde318e29e`; test/history preparation
`c64a7d7d6c4ea0b59bd4d10e870d6952ffa2c4c5`; linked historical plan retained in
`c1fbe09415d81e3633511fc8aeaa3bc3a86bd587`. Branch
`publish/canonical-review-queue-main-20261010`, not pushed.

Only the accepted queue clock, one-shot marker and validated startup-stage hunks
were adapted onto main. Retained activity, first-Lessons seed/restoration,
assignment-ID allowance deduplication, critical statistics and existing project
registrations remain in place. The production graph and Date defaults did not
change. One independent source/spec review of the new integration was CLEAR.

## Focused automated evidence

Actual `WaniKani-StrictFixtureAudit` / `StrictFixtureAudit`, owned iPhone 17,
iOS26.0.1/23A8464, device `67109B9F-D2FE-42FD-83E0-92AAE86306DD`.
UTC `2026-10-10T21:00:36.764Z`–`2026-10-10T21:04:25.138Z`: exit0;
16 methods, 26 executions, zero failures, skips or expected failures. The complete
quiet log and both complete result exports were read. [Log](focused01.log),
[summary](focused01-summary.json), [test tree](focused01-tests.json).

| Focused boundary | Methods | Executions | Result |
| --- | ---: | ---: | --- |
| Queue deadline/retry, marker refusal and same-process consumption, legacy bootstrap | 4 | 6 | Pass |
| Actual typed fixture-root isolation | 1 | 1 | Pass |
| Review load/refusal/retry | 3 | 4 | Pass |
| First-Lessons coherence/restoration/refusal | 3 | 4 | Pass |
| Active lesson allowance restoration | 1 | 1 | Pass |
| Critical account coherence | 1 | 1 | Pass |
| Retained activity refresh failure/recovery | 1 | 1 | Pass |
| Explicit authentication selectors and local cancellation | 2 | 8 | Pass |

The host/run-ID was `review-queue-main-integration-host-20261010`, with UI-testing
and deny-all guards. Built strict dylib SHA256:
`2c8dd01f6cfe1d6d9914d743e00f5ddd33aa586dc0f6d90ebab839e184d0de28`.
Compatible DerivedData was reused, with a unique focused01 result bundle. This is
not a clean milestone suite, XCUITest, manual interaction or screenshot evidence.
Two existing redundant-`#require` compiler warnings remain recorded in the log;
no assertion was weakened. Historical REDs retain their original source scopes;
no fresh main-base RED or sum of historical runs is claimed.

## Manual and website acceptance

At this continuation, Computer Use again reported a locked Mac and failed
automatic unlock. Manual verification is **blocked-verification: human Mac unlock
required**. No UI retries, lock/security changes, manual input, appearance change,
fresh screenshot, VoiceOver check or current-candidate Simulator credit occurred.
The test run is automated evidence only. All historical namespaces remain intact.

Earlier public read-only Helium Rate Limit observations reached the official
URL/title but showed a blank body. See the unchanged
[historical manual log](../fixture-canonical-review-queue-rate-limit-2026-10-10/manual-test-log.md).
There is no fresh rendered-site observation or current-product comparison here.
Historical screenshots are not recertified or counted as fresh acceptance.

REVIEW-029/030 and related AUTH-007/008 remain **partial**. After human unlock,
manually exercise the current committed product in a new owned ordinary
rateLimited namespace: startup, the real three-second cooldown if observable,
actual Retry, twelve items/24 questions with a blank answer, same-namespace
relaunch without another429, Today/Progress navigation and preserved counts.
Then check Light/Default, Dark/Default, Accessibility Medium, keyboard/focus,
representative VoiceOver and read-only final website comparison. A missed short
cooldown window stays automated-only; do not extend it or reset stores.

No answer or review submission, live429 induction, live account write, credential
access, inventory verdict promotion, exclusion or full-parity completion claim.
The unchanged October8 plan is now retained beside the historical packet so its
relative link resolves; the earlier preparation map describes its own base.

## Technical Analysis

Problem: queue failures landed in startup synchronization, and a fixed study
timestamp could prevent retry expiry; root reconstruction could rearm the fault.
Solution: keep operational time separate, persist a validated queue-only one-shot
marker, and place the fault at queue entry for the validated fixture profile.
Marker consumption is synchronized within this process and leaves the account
envelope unchanged. Cross-process locking, crash-atomic disk persistence,
concurrent-VM global deadlines and rateLimited lesson completion are not proved.
The focused main-base checks pass; manual and visual acceptance remain open.
