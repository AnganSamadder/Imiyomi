# Profile coherence manual acceptance plan — October 6, 2026

This pre-execution plan is preserved as the intended test, not as a result. Execution occurred under the root's exclusive lease at 16:23–16:35 UTC. See [README.md](README.md) for actual observations and deviations: offline startup never permits review mutation; default submission failure remains uncertain; only the explicit non-acceptance fixture variant permits retry.

## Ownership and prerequisites

- QA owns only the eventual profile-coherence evidence packet; no product, project, shared infrastructure or evidence-index edits.
- Target only clone `6477733E-EFE8-47A0-B003-E122FE2F4E22` (WaniKani Review Count QA 20261006). Preserve all existing namespaces and other devices. No erase/reset/shared-service changes.
- Install only the supplied committed app on this clone. Verify installed binary hash and actual PID arguments/environment before each interaction; retain only non-sensitive guard fields in evidence.
- Required arguments: `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario <profile>`, plus explicit text category. Do not use `-FixtureReviewSingleRadical` for these coherent account profiles.
- Required actual environment: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, exact unique run namespace. Inspect process argument/environment allowlist before tapping anything after each launch/relaunch.
- Fresh namespaces: `profile-coherence-highWorkload-manual-20261006`, `profile-coherence-offline-manual-20261006`, `profile-coherence-submissionFailsOnce-manual-20261006`. No reset selector.
- Binding to Simulator must confirm the clone's window. If another window is selected, use the observed Window menu to choose the clone before interacting with app controls.

## Website observation

Before native acceptance, inspect the existing public Helium Reviews guide at `https://knowledge.wanikani.com/widgets/reviews/` through Computer Use. Select its observed tab without opening authenticated study or account controls. If getApp initially exposes an account tab, immediately switch to the public guide; do not screenshot or retain account fields. Record exactly what source can support: due-item versus priority-item units and the entry action, not live review mutation, fixture queue identity or transient failures.

After native acceptance, reobserve the public guide and compare native count/action semantics. Preserve URL/time/visible structure and a non-sensitive screenshot only if a documented export mechanism is available. Do not invent live review parity from the guide. Unexpected account AX exposure must be described narrowly without copying values.

## Acceptance criteria and navigation

All counts below are root-provided candidate expectations and must be verified against the supplied committed fixture contract before execution. Exact subject content/answers must come from visible fixture content or the committed synthetic fixture, not guesses.

### highWorkload

1. Light/Default fresh launch → Today. Expect 200 due reviews. Scroll to forecast; expect a separate group of 40 new reviews at +1 hour. Record current count, future increment and cumulative total independently.
2. Open Reviews through the Today action. Expect the high-workload numeric-radical fixture; inspect initial question count, subject label, answer field and keyboard reachability. Do not claim manual proof of all 200 distinct identities: focused contracts supply that separate evidence.
3. Enter the displayed radical's valid meaning, Submit, inspect correct feedback, and Next to accept precisely one assignment. Confirm the next subject differs and no 200-item completion claim is made.
4. Return Today → Refresh. Expect 199 due, future +40 unchanged and corresponding cumulative total adjusted once. Scroll/back behavior must remain usable.
5. Relaunch same namespace, reverify guards, inspect Today 199 and Reviews next remaining subject. No reset or grading of another item is necessary.

### offline

1. Dark/Default fresh launch → Today → Reviews. Expect the contract's first queue request to surface an offline error with a retry action; do not use OS network settings to simulate it.
2. Tap Retry. Expect coherent twelve-item queue, question/subject presentation and working navigation. Capture error and successful recovery as separate evidence states.
3. Complete the first synthetic subject's required question halves, using visible or committed fixture answers. Observe grading and acceptance boundary. Return Today → Refresh; expect eleven due and unchanged future arrival groups.
4. Confirm the first failure did not silently reseed, dismiss or mutate the queue. If the fixture fails before Today loads, record actual behavior rather than forcing the planned route or inventing a queue-level error.

### submissionFailsOnce

1. Dark/Accessibility Medium fresh launch → Today → Reviews. Verify twelve due items and readable question/answer/Submit controls, with keyboard shown.
2. Complete both halves of the first kanji. At Next/acceptance, expect the deliberate first submission failure. Capture the exact error, retry controls and retained accepted-answer feedback.
3. Navigate safely to Today and Refresh if the UI permits; expect twelve due while acceptance is unresolved. Reopen Reviews and confirm pending recovery instead of a fresh graded item. Do not bypass any uncertainty/confirmation UI.
4. Retry the pending fixture submission once. Expect one acceptance only. Return Today → Refresh; expect eleven due, future arrivals retained. Reopen Reviews and verify next subject/remaining count.
5. Relaunch same namespace and reverify guards. Expect eleven and no reappearance of the accepted item or repeated pending request. Exact duplicate-write/ledger claims require focused test evidence, not screenshots alone.

## Appearance, accessibility and evidence budget

- Representative Light/Default high workload, Dark/Default offline recovery, Dark/Accessibility Medium failed-submission recovery. Capture keyboard reachability, scroll/back, error/retry and resumed state where relevant. This is not a complete appearance cross-product.
- Inspect AX labels, values, hints and control reachability. Retain spoken VoiceOver as unverified unless actual speech observation and safe supported controls become available. Do not alter host accessibility/security configuration.
- Aim for 6–8 distinct captures across the three journeys: high-load count/forecast and postacceptance/relaunch; offline error and recovered/accepted count; submission failure with pending count, retry result and relaunched state. Add a capture only for an important distinct defect or transition.
- Filename prefix maps to stable inventory IDs supplied/confirmed at handover, likely TODAY-003/004 plus exact Review error/retry/restoration IDs. Confirm IDs in inventory rather than inventing numbers.
- Each manual log entry records timestamp, commit, device/OS, namespace/profile, appearance/text size, exact controls and inputs, expected/observed behavior, screenshot, AX notes, official comparison and follow-up. Separate manual, static and automated evidence.
- Open each durable screenshot after capture; retain unmodified fixture-only images, hashes and source commit. Never store owner account captures, credentials, personal data or temporary attachment references as final evidence.

## Handoff and stop conditions

No UI/build/browser actions until explicit lease. Once leased, report meaningful defects immediately, preserve state and avoid broad troubleshooting or extra builds. Root's compatibility test result (8 methods / 10 executions) is supporting evidence only and must be inspected or attributed accurately; no new automated run is required for this preparation.

At completion, release UI lane explicitly with device/PID/namespace/last visible state, then finish the evidence-only conventional commit. No push/PR or inventory promotion. Whole parity remains incomplete; these three journeys cannot prove every profile, 200-item completion, all transient states, production writes or full website session parity.
