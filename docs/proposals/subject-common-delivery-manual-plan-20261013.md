# Subject/common delivery manual composition plan

Target committed source is `b8e839e2a0952713a6daa0e2e97ed0b2565235cf` on `publish/subject-common-readers-20261013`. Root reports the fresh delivery native job ended PASS, 13 methods and 21 expanded executions, with its full summary/tree read. This document is a plan only. No new manual, GUI, build, test, network or store operation was performed here.

## Launch and safety boundary

Root keeps the sole native/GUI lane. Before initial input and each cold relaunch, use the existing actual-process guards for fixture mode, deny-all, exact namespace, owned executable/device and installed debug hash matched to the delivery receipt. Do not reuse old screenshot coordinates or AX indices. Observe each control again before tapping it.

Use four distinct new namespaces. Proposed names are `delivery-held-subject-20261013-01`, `delivery-common-active-20261013-01`, `delivery-common-empty-20261013-01` and `delivery-common-workload-20261013-01`. If a proposed name has already been used, choose and record a new one. Never reset or silently reinterpret a captured namespace. Retain each namespace unchanged for its own cold check.

The existing launch environment is `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and `WANIKANI_UI_TEST_RUN_ID=<that persona's namespace>`. Held argv is:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel -FixtureScriptState read.subjectDetailAdjacent.initial.heldUntilReleased.fail-once-server-503.noPriorData -FixtureManualLoadingControl -AppleLanguages '(en)' -AppleLocale en_US
```

Ordinary argv is the following, with the scenario value exactly `activeMidLevel`, `emptyQueues` or `highWorkload` in its respective namespace:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario <scenario> -AppleLanguages '(en)' -AppleLocale en_US
```

Ordinary launches must contain no script, manual-control, hold, reset, legacy scenario or extra diagnostic selector. Fixture dates use January 15, 2025 as study time; October 2026 wall time does not determine due/future status. Start no Lesson, Review or Extra Study session. Do not edit notes/synonyms/settings, resurrect a subject, open an owner store/device or trigger live mutations. The held fixture release is the intended diagnostic control.

## Held Subject journey

Use Light/default for this new-source composition spotcheck. IDs below come from the imported canonical Subject packet.

1. Inspect Today before starting study. Expect 3 Lessons/12 Reviews, under TODAY-001/003. Open the visible Settings tab, scroll until Subjects is visible, then tap Subjects once, `settings-subjects`. Confirm Catalog shows Room 301 In Reviews, Part 302 Burned and Roof 303 Locked, under SUBJECT-005/034. If entry opens Room unexpectedly, record the route discrepancy, use native Back to inspect Catalog, and do not claim a correct first entry.
2. Tap Room, `subject-cell-301`. Expect retained Room identity plus `Loading adjacent subjects...`, `subject-detail-adjacent-loading`, with no neighbor. Without releasing, tap Related, `subject-detail-section-related`, then Part component, `subject-detail-components-302`. Tap its Progress jump, `subject-detail-section-progress`. Expect kanji/Burned, explicit fixture dates, no next review and no lifetime accuracy/streak, under SUBJECT-014/034/037. Never release the child.
3. Tap native Part Back to Room. Scroll to the adjacency card if needed. Expect `Adjacent subject loading interrupted` and Retry on retained Room. Tap adjacent Retry, `subject-detail-adjacent-retry`, and observe held loading. Tap the visible `Release Fixture Loads`, `fixture-release-held-loads`, once. Expect adjacent-only 503, primary content retained and Retry, under SUBJECT-043. This first released failure after cancellation checks that cancellation did not skip the fail-once outcome.
4. Tap adjacent Retry again, observe held loading, then the visible `Release Next Fixture Load` once. Expect Next Kitchen, no 503/loading/error, under SUBJECT-043/031. Exact consumed-attempt counts remain the native contract's evidence, not a UI claim. Do not assume a button-created Retry task cancels when another detail is pushed; the imported manual evidence establishes cancellation of the initial view-owned load instead.
5. Tap Next Kitchen, `subject-detail-next`. Confirm Kitchen identity and its independent held read. Use native Back without releasing Kitchen. Room must retain recovered Next Kitchen. This is the bounded child-cancellation/retained-parent check, under SUBJECT-031.
6. While Room is open, cold-launch only the owned app with identical namespace and argv. Pass the process guards again. Expect Room route restoration at the top and a held reconstructed adjacency read. The controller's visible label may reset to `Release Fixture Loads`; that does not rearm the durable 503. Tap the currently observed release control once. Expect direct Kitchen recovery with no 503, under SUBJECT-043/042.
7. Back to Catalog, Done, inspect Today and tap Refresh. Expect unchanged 3/12. Use Today `View critical items` if the diagnostic overlay obstructs the Progress tab. Expect `No retained review statistics are available to identify Critical Items.` and retained Burned Part, under PROGRESS-006/013. Do not count a blocked tab tap as navigation success.

## Ordinary named accounts

Repeat this short read-only sequence in each separate ordinary namespace. IDs are from the imported common-account and Critical-copy packets.

| Persona | Today, before/after Refresh | Progress retained data | Catalog/Detail sample |
| --- | --- | --- | --- |
| activeMidLevel | 3 Lessons/12 Reviews | Spread 10/12/3/1/0; Today/prior 18/14 Reviews at 91%/95%; 2 recorded days | Level 1 Catalog 9 of 23 unlocked; Part 302 and Roof 303 Locked. Part unassigned. |
| emptyQueues | 0/0, with future Review forecast retained | Same spread and retained activity as active; empty current queues do not erase history | Level 1 Catalog 6 of 23 unlocked; Part/Roof and former Lesson references Locked. Part unassigned. |
| highWorkload | 15 recommended Lessons, 80 available in Advanced, 200 Reviews | Spread 240 Apprentice radicals, all other groups 0; 18/14 Reviews at 86%/93%; 2 recorded days | 320 of 320 unlocked; subject 1000 is a radical, Apprentice 2, with its declared synthetic dates. |

For each persona:

1. Inspect Today and tap Refresh without starting study, under TODAY-001/003/016. Keep recommended workload Lessons separate from the full available count.
2. Open the visible Progress tab or observed Today `View item spread details`. Inspect the spread, retained Reviews and Days. Tap `Refresh Progress`. Counts must remain unchanged; account start date remains unavailable, under PROGRESS-005/007/013/016/036. Inspect Critical Items for the exact no-retained-statistics sentence above, under PROGRESS-006. Event-backed period percentages are valid; they do not establish lifetime subject accuracy.
3. Open Settings, scroll until Subjects is visible, and tap its visible row once. Confirm the persona's Catalog, then tap `subject-cell-302` for active/empty or `subject-cell-1000` for workload. Tap the Progress section jump. Active/empty Part must say not yet unlocked, with no assignment/date/next-review/accuracy/streak. Workload must show Radical/Apprentice 2 and its existing dates, with no lifetime accuracy/streak, under SUBJECT-005/034/037. Record any unexpected initial Room destination separately; the earlier offscreen-AX detour is not a first-entry precedent.
4. Leave the sample Detail open. Cold-launch the same namespace/argv, then re-admit the process. Inspect the restored identity, tap the freshly observed Progress jump and confirm unchanged progression/history absence. Native Back then Done must expose the same Today counts. Return to Progress for a brief retained-count/Critical-copy readback. These are SUBJECT-042 plus the same Today/Progress IDs. Expect identity restoration, not tab selection or scroll-offset restoration.

Do not expand this spotcheck into another full Search, empty-study destination, practice, content or website campaign. Those imported observations retain their original source and limits.

## Evidence scope and stopping rule

Retain the prior packets unchanged: `subject-adjacent-canonical-active-2026-10-13` at `5d7cd218`, `progress-critical-retained-empty-2026-10-13` at `cb49bb45`, and `mock-common-named-accounts-2026-10-13` at `65e6cc81`. They contain prior four-mode evidence for specific loading/interruption/recovery, progression, copy, count and retained-history families. They do not prove every route in all four modes, spoken VoiceOver, measured contrast, complete touch targets or full parity.

The new-source minimum is the Light/default composition walkthrough above. Capture the key state after each transition, with source/binary hash, namespace/persona, device, actual control/action, appearance/text, expectation and observed result. Keep fresh delivery observations separate from the older screenshots. AX readback can support visible semantics but is not spoken VoiceOver. The release overlay's content/Tab Bar obstruction remains a limit. Inventory verdicts stay scoped and partial.

If a guard fails, stop before input. If data or route behavior differs, capture the failure and preserve the namespace. Do not reset it, modify source, switch to owner data or invent a new control to continue. Root decides the next bounded action.

Technical Analysis:

- Problem: native PASS and historical appearance packets do not prove the extracted delivery's manual composition.
- Solution: planned four fresh-namespace spotchecks using existing controls, with held cancellation/recovery and cold restoration separated from ordinary account reader checks and prior appearance evidence.
