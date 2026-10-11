# Picker header: manual result

`LESSON-002`, October 8, 2026, 04:25–04:33 UTC. Product
`d6b384ef571a00e95f5c82610e3dea3e9f3d7640`, containing picker fix `fc15d461`
and separate completion fix `d6b384ef`. Shared build, installed hash, process
guards, device and website limitations are recorded in the
[completion result](../lesson-completion-header-2026-10-08/manual-result.md).
These are manual Computer Use interactions, not XCUITest.

The namespace retained exactly seven accepted synthetic lessons across Light and
Dark relaunches. Picker selection starts local study, not an accepted lesson:
the final Gun batch remains unaccepted. No owner account or network mutation.

| Capture time UTC / appearance | Actual navigation and expected/observed result | Original |
| --- | --- | --- |
| 04:25:20 / Light default | Today 15/25/0 → Lessons: Barb 1/5 → click visible Name section jump. Hero moved offscreen; Advanced picker and Name material remained visible. This is the deliberately scrolled baseline. | [Before picker](simulator/LESSON-002-before-picker-name-position-light-default.png) |
| 04:25:40 / Light default | Open visible Advanced picker → click Cancel. Expected previous position, not forced header. Name material/picker returned at the same visible position. Scoped pass. | [Cancelled](simulator/LESSON-002-cancel-retains-name-position-light-default.png) |
| 04:26:18 / Light default | Reopen picker → select visible Barb only → Batch, Please. Same subject remained, now 1/1. First inline capture caught dismissal still settling; a subsequent observation without any input showed the full Barb hero. No rescue scroll. Scoped pass. | [Same Barb](simulator/LESSON-002-same-Barb-header-restored-light-default.png) |
| 04:28:08 / Dark default | After one local Barb completion and guarded same-namespace relaunch: Today 14/24/0 → Lessons: Big 1/5 → visible Name jump → picker → select Big only → Batch, Please. Full Big 1/1 hero appeared after dismissal settled, without extra input. Scoped pass. | [Same Big](simulator/LESSON-002-same-Big-header-restored-dark-default.png) |
| 04:33:09 / Light default | After seven accepted lessons and guarded relaunch: Today 8/18/0 → Lessons: Ground 1/5 → Name jump → picker → select visible Gun only → Batch, Please. Different first subject, Gun 1/1, showed full hero. No quiz/acceptance followed. Scoped pass. | [Different Gun](simulator/LESSON-002-different-Gun-header-restored-light-default.png) |

The cancel/reopen/start sequence exercises a new presentation after cancellation;
no stale successful intent was observed. AX exposes the new subject/1-of-1 identity,
but no spoken VoiceOver focus result is claimed. The Name jump is a native control
that moved content, not generic swipe validation. Larger-text picker, repeated
multi-batch races, measured targets/contrast, orientation and full picker behavior
remain unverified. The larger-text study's picker was below the fold and not
activated; earlier generic Computer Use scrolling failure is not an app pass.

## Comparison and verdict

The previous cropped same-subject hero remains in
[the first-lessons packet](../first-lessons-initial-behavior-2026-10-08/simulator/LESSON-002-selected-batch-light-default.png).
The new Light/Dark originals demonstrate restored full headers sequentially
against that native failure. Official First Lessons in Helium remained blank on
the post-fix visit; no rendered website matching or exclusion is claimed.
Whole `LESSON-002` stays partial despite these local passes.

## Technical Analysis

Same-subject batches bypass the subject-ID-change scroll reset. The successful
picker-dismissal intent now requests the existing header anchor. Cancellation
still keeps the prior position. Native manual evidence supports those bounded
outcomes; independent source review found no guard/focus/callback regression.
