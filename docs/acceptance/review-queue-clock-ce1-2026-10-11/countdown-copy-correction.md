# One-second countdown copy correction

Current417 manual startup at October12 00:03 UTC visibly rendered Rate limited.
Retry available in1 seconds. while the real queue cooldown had one second left.
The task's actual Computer Use frame and manual-test-log.md retain that failure;
no extended/re-armed timer or fabricated screenshot recreates it.

Change only ReviewSessionViewModel.retryStatusMessage's positive-countdown display
string to second for1, seconds otherwise, matching the existing Lesson grammar.
No deadline/calculation, guard, fallback, saved state, mutation or network change.
Accepted-pending fallback and elapsed-window text remain unchanged. This source
inspection is a narrow copy review, not a new shared-runtime or pixel QA pass.

No new test for a static label. Replay the existing canonical queue-restoration
and exact-deadline load-retry methods to protect the adjacent behavior; preserve
their actual result and committed build identity. The existing16/25 native result
continues to belong to417, not this copy commit. Manual corrected countdown and
remaining four-mode/relaunch/official-reference gates remain pending.

Technical Analysis: a display-only singular/plural branch fixes the observed
wording without changing positive-cooldown eligibility or consumption. Native
compilation and two meaningful neighboring retry contracts are the next checks;
manual evidence must establish the corrected rendered state separately.
