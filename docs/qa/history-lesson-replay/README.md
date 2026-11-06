# Lesson replay from Last Answers

Verified on 2026-11-06 against base `3771ec2` and app candidate `df3e6c5`. All accounts, persisted state and screenshots are synthetic. Execution used isolated storage and denied external transport on an owned iPhone 17 Simulator. No live account or physical phone was used.

## Behavior and boundaries

Reviews → Last Answers now offers Redo Lessons for the full attempts retained by that session. Correct and incorrect attempts participate. Subjects appear once, newest first, using their newest retained snapshot. Empty History and cooldown-only display rows do not start replay. An unsupported subject type receives an explanation instead of a partial replacement list.

Replay owns a nested navigation stack. Done returns to History from any definition depth; History Done returns to the same mounted review. Next/Previous and subject restoration use the existing exact-list, account-scoped bookmark. Finish clears it. Relaunch requires entering History again; the bookmark does not save pixel offset or an entire modal stack. Existing History Details and Saved Work remain available.

The route captures one Review generation and observes closure before account draining completes. It retires the lesson and live related/recursive definition models, blocks late factories and bookmark writes, and refuses publication of held responses. Ordinary detail routes keep their existing lifetime. Closing a replay also stops new transport for an edit already being saved while its original account-scoped store records the exact attempt's disposition. Proven-unsent edits remain recoverable; accepted and uncertain results keep their existing cleanup or reconciliation rules. Store generation checks and persisted formats are unchanged.

## Focused execution

`Scripts/test.sh` used the generated project, one owned Simulator lane, reusable DerivedData and exact selectors with truthful unit/UI minima. Failure propagation, result identity, transport and runtime-warning guards remained enabled. Results below are separate runs and must not be added together as one broad suite.

| Result bundle under `apps/ios/build` | Candidate | Observed result |
| --- | --- | --- |
| `s04-history-before` | `95401b3`, app source `3771ec2` | 1 UI failed at the missing action after wrong-answer feedback and actual History entry. |
| `s04-history-fixture-02` | `63590d6` | 11 unit passed, no failures/skips; wrapper 0. |
| `s04-history-models-03` | `82573d8` | 40 unit passed, 39 XCTest and 1 Swift Testing; no failures/skips; wrapper 0. |
| `s04-history-ui-05` | `f7e3342` | 3 UI passed, no failures/skips; wrapper 0. |
| `s04-history-definition-before-02` | `93f6bfc` | Held-definition regression failed: the old model published subject content after closure. |
| `s04-history-definition-after-06` | `7f290d1` | 48 unit passed, no failures/skips; wrapper 0. |
| `s04-history-mutation-before-07` | `0ff7019` | Held pending-store regression failed: a never-sent edit reopened as ambiguous with Retry/Cancel blocked. |
| `s04-history-final-models-08` | `df3e6c5` | 57 unit passed, no failures/skips; wrapper 0. |
| `s04-history-final-ui-09` | `df3e6c5` | 2 UI passed, no failures/skips; wrapper 0. |

The final 57-unit batch selects `RetiredDefinitionMutationTests`, `ReviewHistoryDefinitionRetirementTests`, both `ReviewHistoryLessonReplay` test classes, the three fixture replay invariants, and 14 affected detail/read/save/reconciliation methods in `SubjectBrowserViewModelTests`. It proves held-response refusal, exact unsent Retry/Cancel, accepted cleanup without reposting, unchanged-server uncertainty, rate-limit eligibility, account invalidation during bookkeeping, default detail behavior, and protected review/lesson/account bytes with matched future queue/RNG reconstruction.

The separate fixture batch covers fresh and preserved invalid selectors before Reset, exact account/seed revision refusal, ordinary-account preservation and existing Today/Extra Study replay fixtures. The earlier model batch additionally covers original lifecycle/proof barriers, cooldown refusal, draft restoration and custom queue recovery. Native source membership remains explicit in Package.swift; no runtime coverage exclusions were added.

The two History UI methods exercise actual related cards and recursive definitions with a five-point Back tolerance, Previous/Next, Done, reopening, cold relaunch at subject 2/3, Finish/reset, and the retained prompt/draft/count. The dark Accessibility Medium journey also opens existing Details and Saved Work and returns to wrong feedback with Undo intact. The earlier three-test UI run includes the unchanged Saved Work toolbar neighbor.

Earlier attempts remain failures: fixture01 passed 8/9 because the legacy test captured its baseline before ordinary reader setup created the existing lesson-day anchor. UI04 passed 1/3; a multi-subject test typed without keyboard focus, and an old neighbor expected an obsolete runner namespace. Repairs initialized setup before the exact-byte baseline, acquired input focus, and matched the factory's namespace precedence without weakening guards. The first held-definition attempt did not compile due to a missing `try` in test support; it was corrected before the recorded runtime regression.

## Manual and review evidence

Light manual checks used the three-subject fixture. Five normally graded local answers created History entries; the current Speech prompt retained an unsubmitted draft and two questions left. Replay showed Roof, Part and Room once each. Swiping down at subject 2/3 returned to History, reopening restored 2/3, and related Part → Clown → Part navigation retained the outer Done action. Done returned through History to the same draft and question count.

The final `df3e6c5` build was also checked in Dark appearance at Accessibility Medium using the same single-Room fixture as the baseline capture. A normally graded wrong meaning answer opened History, Redo Lessons and the actual related Part definition. Done returned to History; History Done retained incorrect feedback and Undo. No manual pixel-tolerance claim is made; the automated related-card checks assert five points.

| Before, base `3771ec2` | After, candidate `df3e6c5` |
| --- | --- |
| ![History without lesson replay](history-before-dark-larger.png) | ![History with Redo Lessons](history-after-dark-larger.png) |

The before image is a frame from the failing baseline test recording. Both captures use synthetic Room history, Dark appearance and Accessibility Medium on the same Simulator. The recording frame is 942 × 2048 pixels; the final screenshot is 402 × 874 points.

![Done remains above the related definition](history-definition-done-dark-larger.png)

![Three retained subjects in Light appearance](history-entry-light.png)

![Review draft retained after closing replay and History](history-returned-draft-light.png)

Independent actual-diff reviews identified and verified repairs for validation before fixture Reset, false-positive negative tests, held definition publication, and known-unsent save recovery. Final disposition reviews found no remaining actionable defect. Source review supplements execution; it is not a test pass.

The rendered public [first reviews guide](https://knowledge.wanikani.com/getting-started/first-reviews/) distinguishes Recent Mistakes practice from progress-bearing reviews. History replay is the requested native extension, not a claim that the website has this route. No authenticated website, VoiceOver, orientation, hardware/audio-output or physical performance claim is made. [Known broad-suite failures](../test-foundation/known-broad-failures.md) remain outside this focused acceptance.
