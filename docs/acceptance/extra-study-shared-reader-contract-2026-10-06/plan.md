# Extra Study shared-account reader contract

Date: 2026-10-06. Source base: `e0dc0c99`. Status: expected-red source,
uncompiled and unexecuted. No product, project, inventory, website, or Simulator
changes. This follows the inspected
`docs/acceptance/extra-study-account-clock-2026-10-06/plan.md`.

## One actual-root test, two ordinary accounts

`FixtureExtraStudyAccountTests.ordinaryExtraStudyReadsSharedEligibilityAndKeepsPracticeLocal`
is parameterized over `activeMidLevel` and `highWorkload`. It calls
`RootAppRuntime.make` with explicit authenticated fixture selection and deny-all
environment. A production-runtime closure fails immediately if selected. It uses
existing Dashboard/Extra Study factories, VM actions, the local session-store
interface, the account projection actor, and Review accepted-ID read interface.
No test getter or production repository is added or instantiated.

The expected ordered queues come from the declared account seed, not a copy of
the implementation's eligibility filter:

| Mode | Ordinary active account | High workload |
| --- | --- | --- |
| Recent Lessons | `10,11,12,13,22,23,27,30,31,34` | `1000...1239`, 240 IDs |
| Recent Mistakes | `10,18,26` | `1000,1008,1016` |
| Burned Items | Empty | Empty |

Active IDs 10...13 have stage 2. The future cohort contributes 22 at stage 3,
23 at stage 4, 27 at stage 2, 30 at stage 1, 31 at stage 4, and 34 at stage 3.
All ten are already started and retain the declared assignment order. The other
active assignments are Guru or later, or unstarted Lessons 100...102. Every high
review assignment 1000...1239 is started at stage 2; Lesson subjects 8000...8079
are unstarted and excluded. This is not a time-since-lesson rule.

The history seed creates today's first 18 review events newest-first, with wrong
answers at indices 0, 8, and 16. Their subject IDs are the three listed for each
account. The remaining 14 events are more than 24 hours old. The explicit order
therefore checks newest-first mistake presentation. This is a fixture contract
based on existing application behavior, not fresh official-website proof.

## Local practice and reconstruction

Both Today availability and the Extra Study mode snapshot must return the exact
queues above. The test then starts only the three-item Recent Mistakes queue,
enters an incorrect meaning, saves/exits, and reconstructs the root in the same
namespace using the existing process-relaunch admission helper. It requires the
same saved queue subjects, order, draft, feedback, index, and denominator.

After retry, it completes five prompts for active or three for high workload.
Active has two kanji plus one synthetic radical; high has three synthetic radicals.
It checks local completion counters and retained embedded queue, then rereads Today.
The account snapshot remains equal, including assignments, SRS, Review history,
receipts and full-sync date. Protected projection/Review-journal/Lesson-acceptance
bytes remain unchanged; accepted Review IDs and local mutation/external-request
recorders remain unchanged or empty. Practice must not create official mistakes.

The test owns fresh UUID namespaces and disposes only those namespaces afterward.
It does not touch an existing manual account or perform a live study action.

## Expected failure and limits

At the inspected base, ordinary fixture Extra Study takes the browser prefix:
active subject 301 and high subject 1000 for both recent modes. Exact queue
assertions should fail. The test requires the expected Mistakes queue before
starting practice, so a failing baseline does not claim to have exercised the
later session checks. Root must register/run it and preserve actual red output
after the exclusive QA lease and fresh read-only Helium observation, before repair.

After repair, rerun the same contract without weakening IDs or order. Then manually
exercise the committed native flows and compare them with the official website.
This automated source is not manual evidence and does not advance a parity verdict.

This bounded contract does not yet prove eligibility changes after a separate
confirmed Lesson/Review, changed-eligibility saved-session retention, 24-hour edge
timing, dual-clock retry/freshness, rollover randomization, or accessibility. Those
remain in the parent plan. No new root API is needed for the checks included here.

## Technical Analysis

Problem: ordinary Extra Study currently reads a diagnostic browser prefix rather
than the shared account's assignments and latest wrong Reviews.

Proposed verification: one two-account root contract proves exact eligibility and
local-only practice through reconstruction. Root owns the read-only adapter,
clock changes, test registration, execution and final manual comparison.
