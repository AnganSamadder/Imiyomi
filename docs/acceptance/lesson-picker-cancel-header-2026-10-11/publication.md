# Current-main Cancel publication boundary

Base protected main: `2f6b3c7de1f3ecddceb2d318bdb7169a026f7772` (Ground PR149).
Original source/evidence remains on `fix/lesson-picker-cancel-header-20261011`.

| Original commit | Main-based commit | Scope |
| --- | --- | --- |
| 78f6b745ba0783d8df41ef7f22ec2d8ab8a85f19 | 85fbd703 | Cancel viewport request only |
| ca84b71ddd409d976787356a3823e8ad297f5327 | 07a3a291 | Existing strict selector registration/results |
| 970bf1a5 | 42ba95a4 | Current manual packet |

Authors and original dates were retained. `git diff --name-status ca84b71d
07a3a291 -- apps/ios/WaniKani apps/ios/WaniKaniCore apps/ios/WaniKaniTests
apps/ios/WaniKaniUITests apps/ios/project.yml` is empty. Thus the native
source/test/project configuration equals the tested/manual source; the main-based
candidate only adds already-published Ground docs/registry and these packet docs.
No source rerun, rebuilt app or new visual certification is invented for that
history transplant. Ground and earlier Lesson comparison links resolve on this
main-based tree. The original tested tree's sparse checkout does not expose the
Ground manual packet, which was published separately through PR149.

This branch is a draft delivery boundary. Fresh post-fix official-site comparison,
later-subject Cancel, gesture dismissal, spoken VoiceOver, orientation and
large-text Ground notice visibility remain unverified. No inventory/index verdict
promotion or whole-ID completion is included. The native bounded header fix and
focused6/6/manual18 results remain accurately scoped.

## Technical Analysis

Problem: the accepted main baseline and original bounded candidate have different
history, and scoped native checks cannot establish full rendered-site parity.
Solution: preserve the three original commits through additive cherry-picks,
prove source equivalence, retain evidence provenance and deliver as a draft with
the blocking checks named.
