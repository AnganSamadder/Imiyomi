# Workload persona — bounded manual acceptance plan

Prepared October 6, 2026 before the UI lease. This is the preserved pre-execution plan, including its then-open assumptions; execution and deviations are recorded in [README.md](README.md). Manual execution finished at 17:12 UTC on committed product `12d9fc78`.

## Ownership and launch boundary

Own only this evidence directory. Preserve earlier packets and namespaces. Do not edit product, project, shared infrastructure or inventory. Use only clone `6477733E-EFE8-47A0-B003-E122FE2F4E22`, iPhone 17 / iOS 26.0.1, and new namespace `workload-persona-manual-20261006`.

Install the root-supplied committed app; independently verify its installed debug-dylib hash. Use `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario highWorkload`, exact namespace, and explicit text category. Before every interaction following launch/relaunch, verify actual PID arguments and allowlisted `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and exact `WANIKANI_UI_TEST_RUN_ID`. Never add a reset selector or single-radical probe. Do not touch any other Simulator or fixture namespace.

Use Computer Use and dedicated Simulator taps/swipes for manual controls. Shell launch/capture and automated checks do not establish manual interaction. All study acceptance is local fixture-only; no official live lesson, review, setting or other account mutation.

## Candidate contract and acceptance limits

Root describes eighty unique lesson subjects `8000...8079`, two hundred due review subjects `1000...1199`, and forty future review subjects `1200...1239`: all 320 synthetic radicals at level 1. This is a synthetic level-1 workload persona, not a mid-level account. Initial 320 assignments comprise 240 at stage 2 and 80 at stage 0. Source preparation observed lesson meaning `Fixture ID`, stable ID ordering, and explicit synthetic-only mnemonic text. The final committed build must be reconfirmed against this contract.

Root's review reports that accepted-lesson/review transitions in Progress and catalog remain static/open. Post-acceptance 241 Apprentice below is a desired coherence check, **not a supplied implementation guarantee**. If the installed product retains240, record the exact mismatch and keep it open. Root is still repairing a long-history diagnostic conflict; no UI lease or final build has been supplied for this plan.

Keep distinct:

- Account metadata level versus maximum subject level versus displayed Current Level.
- 80 available lessons versus the daily recommended allowance versus selected batch size.
- 200 due reviews versus 40 future arrivals versus 240 started subjects.
- 320 total subjects versus 240 initial Apprentice subjects versus unstarted lessons.
- Question progress versus accepted lesson submission.

Expected after exactly one accepted lesson: 79 available lessons, the accepted lesson absent from the unstarted picker, 241 Apprentice if the lesson enters SRS stage 1, still 200 currently due reviews, and unchanged forty original future arrivals. A newly started lesson's additional forecast time must follow its actual fixture contract, not an invented live SRS schedule. Confirm whether the daily recommendation should become 14 or stay capped at 15 before crediting it; report the underlying allowance behavior separately. Static metadata and all-80/all-320 uniqueness require contract evidence; manually sampling a picker is not exhaustive proof.

## Official reference before and after

Observe rendered <https://knowledge.wanikani.com/getting-started/first-lessons/> in Helium through Computer Use before native interaction and again after the final native state. Root observed the public guide at approximately 16:36–16:37 UTC; that is context, not this QA's independent observation. Use the existing public tab if safely identifiable; preserve owner tabs and do not open a live lesson.

Record the guide's visible lesson entry, Advanced selection, batch/progress, study/quiz navigation, labels, ordering and illustrations. Distinguish public instructional illustrations from an exercised authenticated website control. If a relevant official Progress/level source is safely linked, observe it read-only; otherwise keep the specific website comparison unverified rather than navigate speculative account URLs. Record URL/time, limitations and permitted capture. If durable screenshot export is unavailable, preserve a detailed written observation; no undocumented capture workaround.

Native adaptation comparison must preserve count units, availability/recommendation distinctions, study-before-quiz, subject identity, and acceptance boundaries. Synthetic numeric radical content cannot prove official mnemonic, reading, audio or subject-content parity.

## Manual sequence

| Step / candidate IDs | Actions and acceptance |
| --- | --- |
| Fresh Today — TODAY-001/002/003/005/007/008/009, AUTH-013 | Light/Default guarded launch. Inspect lesson recommendation and Advanced total separately, review200, future40, current level1 and progress. Scroll to forecasts and level card. Record all actual labels and units. |
| Progress baseline — PROGRESS-001/003/004/005/012/013/018/020 | Open Progress manually. Expect level1, started Apprentice240, other stages0 where applicable, radical total consistent with320, no invented kanji/vocabulary population. Record available/locked/unstarted treatment. Refresh once; counts must be stable. Inspect freshness without assuming wall-clock time equals fixed fixture clock. |
| Picker and order — LESSON-001/002/003/034 | Open Lessons/Advanced through an observed action. Inspect count80, available batch sizes and selection affordances. Sample first several numeric IDs and a later scrolled segment; do not claim all80 manually verified. Prefer the visible UI's one-item batch or single selection to isolate one acceptance. Do not select a 15-item session then imply it is one item. If one-item selection is unavailable, record exact blocker before proceeding. |
| Study and interruption — LESSON-004/007/009/014/025/026 | Start the selected first synthetic radical8000 only. Inspect identity, meaning and explicit synthetic mnemonic, tab/back/next controls. Leave and return using native navigation; terminate/relaunch same namespace with guards reverified while unfinished. Expect exact selected lesson and study progress restored, no decrement of available lessons yet. |
| Quiz — LESSON-015/016/018/022/023/029/030 | Reach Quiz manually; enter the committed fixture meaning. Show keyboard and inspect field/Submit reachability. Submit and take the visible acceptance/completion action once. Record question counter, correct feedback, acceptance versus grading, and completion destination. No need for deliberate wrong answer or a second accepted lesson in this bounded slice. |
| Account coherence — TODAY-001/003/007/009, PROGRESS-001/003/005/013 | Return Today, Refresh, inspect79 Advanced availability and recommendation separately; review200 and original future40 retained. Open Progress and Refresh; expect exactly one new started Apprentice if contract says241. Reopen picker to verify8000 absent and next8001 present. Record stale/contradictory data as a defect rather than refreshing until it disappears without explanation. |
| Accepted restoration — LESSON-025/026, PROGRESS-013 | Terminate/relaunch same namespace and verify guards. Reinspect Today79, correct recommendation, Progress stage count and picker absence. No second acceptance or namespace reset. |

## Appearance and accessibility sampling

Start Light/Default for Today/picker/Progress. Switch to Dark/Default during study and inspect retained state. Use Dark/Accessibility Medium for quiz, completion, Today and Progress, relaunching the same guarded namespace if text-size selection requires it. Record which exact states received each appearance; do not claim a full cross-product.

Inspect keyboard focus, back navigation, scroll reachability, tap labels, wrapping/truncation and visual contrast. Inspect accessibility values and hints. Attempt native Simulator VoiceOver only if a documented safe control is available; do not change host security/accessibility settings. AX inspection is not a spoken VoiceOver pass. Test portrait only unless the committed supported-orientation contract authorizes an additional orientation.

## Evidence and handoff

Aim for 6–8 distinct screenshots: initial Today/Progress, Advanced picker, interrupted study restoration, keyboard quiz, completion, accepted count/Progress, final relaunch. Add only for a materially different defect. Every filename maps to a confirmed inventory ID; log timestamp, app SHA/hash, device/OS, exact namespace/arguments, appearance/size, controls/inputs, expected/observed behavior, screenshot and website reference. Open durable PNGs after capture. Preserve screenshots under this directory, never temporary attachments or private pages.

No new automated tests are assigned to QA; root's focused results are supporting evidence and must be attributed. Do not infer whole-persona correctness from counts. Record exact blocked reasons for unavailable live comparison, transient states, fixture authority, or accessibility controls. No inventory-wide promotion from this slice.

On completion, explicitly release the UI/Xcode/Simulator/Helium lease with last PID, namespace and visible state before evidence-only conventional commit. Report concrete defects promptly without source changes. No push.
