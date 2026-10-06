# Progress stage details and confirmed subject reader — manual plan

Prepared October 6, 2026, before the new exclusive UI lease. This is a plan, not verification. The integrated acceptance criteria in `docs/acceptance/progress-stage-details-2026-10-06/plan.md` were read in full. Candidate product is `185aa4876b4a969b16189ab685b50f6dbab6349d`; installation waits for root's successful committed build, exact dylib hash and explicit lease.

## Scope and safety

Own only this new packet. No product, inventory, shared project or old evidence changes. Use only QA clone `6477733E-EFE8-47A0-B003-E122FE2F4E22`, iPhone 17 / iOS 26.0.1 (23A8464). No build, Simulator or Computer Use actions before the lease. Independently verify the installed product hash afterward.

Preserve primary namespace `confirmed-account-projection-manual-20261006`, scenario `highWorkload`: only lesson 8000 and review 1000 have been accepted; 1001 is ungraded. **Accept no additional item.** Preserve the separate read-only `confirmed-account-projection-active-manual-20261006`, scenario `activeMidLevel`, and every older namespace. Do not reset or launch the prepublication legacy workload namespace.

Before every post-launch interaction, verify actual PID arguments and the three allowlisted guards: `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and the exact `WANIKANI_UI_TEST_RUN_ID`. Arguments must include `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario` with the intended scenario and explicit default or Accessibility Medium text category. No production token, reconciliation override, persistence edits or live mutation.

## Official comparison

In Helium, select only the existing public Incognito Item Spread guide: <https://knowledge.wanikani.com/widgets/item-spread/>. Observe before native testing and again after the changed screens. Preserve owner tabs without selecting them. Record actual times, stage labels, stacked blue/pink/purple type colors, graph Details, compact table behavior and Burned's table-only placement. Distinguish instructional illustrations from live controls and actual responsive behavior. Store a permitted screenshot only if documented export exists; otherwise preserve a detailed URL/time observation and export limitation.

Compare the final native stage-specific Details sheet with the official hover/global Details presentation. A native adaptation must preserve stage identity, type counts, total and discoverable action. Do not silently dismiss terminology differences (native Guru I/II versus the guide's Guru V/VI illustration).

## Manual acceptance sequence

| IDs / family | Steps | Expected result and boundary |
| --- | --- | --- |
| TODAY-001/003/016, PROGRESS-005/013 | Launch the preserved primary namespace with guards verified. Read Today, refresh, open Item Spread. | Retain 14 recommended / 79 available / 199 due and 241 Apprentice without another acceptance. Fixed January 2025 display clock versus October 2026 mutation time remains explicit. |
| SUBJECT-006/013/034/042 | Settings → Search → 8000 → result → Progress jump; read all progression fields, Back. Repeat for 1000. | 8000: newly started Apprentice I; 1000: confirmed Apprentice III. No fabricated Guru 1, passed date or stale next-review date. Record actual fields and dates rather than assuming an official interval. Correct subject identity/type must accompany the state. |
| PROGRESS-018, TODAY-027/028 | Open Graph and manually open each of eight Details buttons: Apprentice I–IV, Guru I–II, Master, Enlightened. | Primary totals 1/239/1/0/0/0/0/0. Each sheet names the selected stage and shows Radicals, Kanji, Vocabulary and Total, including zero. For this radical-only fixture, radical count equals total and other types are zero. Every sum must match the graph. |
| PROGRESS-018, navigation | Exercise Done, downward sheet dismissal and documented keyboard cancellation on separate sheet visits. Open a different stage after dismissal; scroll to the last stage; switch Table → Graph → Table; leave and re-enter Progress. | No wrong-stage/stale sheet data, duplicate modal, stuck sheet or lost access to controls. Returning from a sheet preserves Graph and useful scroll context. Record actual re-entry selection rather than inventing a persistence requirement. |
| PROGRESS-005/018, mixed fixture | Launch the preserved separate active namespace, reverify guards. Inspect stacked graph and all eight Details, including zeros and nonzero mixed-type stages; compare category table. | Graph totals 0/1/1/1/7/2/2/2; record actual type splits for each. Table totals 3/9/2/2/1. Existing Today 4 Apprentice due versus Progress 3 total is a known separate failure, not a coherence pass. No study action. |
| PROGRESS-005/018, accessibility/layout | Sample changed table, graph and sheet families in Light/Default, Dark/Default and Accessibility Medium. Inspect compact table AX hierarchy; scroll all rows/stages and final sheet. | One complete semantic row per category, not five duplicates. Full type names, intact digits, reachable Done/Details, usable scrolling and no meaningful clipping. Inspect touch target size visually and through available semantics; do not assert an exact measured size without evidence. |
| SUBJECT-034, restoration | Relaunch primary namespace with guards checked; revisit both subject details and retained counts in another appearance. | Confirmed state remains correct and counts unchanged. Do not re-answer 1001 or replay accepted operations. |
| Supported orientation / spoken VoiceOver | Inspect the declared supported orientation before a bounded native rotation check, if allowed. Attempt spoken VoiceOver only through an existing documented Simulator/tool path. | Record unsupported orientation or unavailable spoken audio precisely. No host security/accessibility setting changes. AX evidence does not count as spoken VoiceOver proof. |

## Evidence and exit

Capture distinct repaired states, not every duplicate sheet. The written log must still enumerate all eight manually opened stage sheets and their counts in each fixture. Every capture records UTC, app SHA/hash, device, namespace, state and appearance. Reopen all durable images before committing. Root's focused test results remain separately attributed; no XCUITest replaces these interactions.

Stop on unsafe account boundaries, changed persistence authority or unexpected accepted mutation. Report concrete failures and preserve their screenshots; continue only safe read-only checks. Release the exclusive lane with last PID/namespace/native screen/browser tab before writing the final report. Commit only this packet locally; no push. Neither this plan nor a successful bounded repeat closes full parity.
