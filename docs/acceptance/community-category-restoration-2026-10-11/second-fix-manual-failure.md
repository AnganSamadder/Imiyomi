# Second category-lifetime candidate — manual failure

COMMUNITY-006/033/037 bounded route check, 2026-10-11 approximately12:05–12:07UTC.
Committed candidate9c88469e, compiled and installed app-code library SHA256
`a0ba099d5716785c8c7b509a04e302c6bda1c2f51c1d967690b15633449b6be4`.
Owned iPhone17/iOS26.0.1/23A8464, device67109B9F-D2FE-42FD-83E0-92AAE86306DD.
Same retained synthetic `community040-20261011-static-manual-01` namespace;
`communityLoaded`, static spoiler overlay, authenticated fixture. No reset/reseed.
Light/default/portrait/software keyboard off. Guarded PID69252 argv and all three
UI_TESTING/NETWORK_DENY_ALL/exact run-ID values checked before interaction.
The first attempted installed-library lookup used the prior bundle path and failed;
the actual PID's new C185CFB4 bundle was then checked and matched the build hash.

1. Install the just-tested committed build and launch with the same fixture guards.
   This command supports, but is not itself, manual route evidence.
2. Inspect actual Simulator pixels and full accessibility tree through Computer Use.
   Saved topic1003/Top Replies/one server-ranked post940402 restores, with its spoiler
   concealed and no answer descendant. Expected category Japanese Language is absent
   in both pixels and accessibility. Capture03 preserves the failed header.
3. Tap the visible native Back control at window105,365. Actual fresh pixels/AX
   show Community root with Latest selected and Community Content Unavailable,
   recovery actions and Retry. Capture04 preserves this additional observation.
   No retry, topic mutation, account or external destination was activated here.

Result: **FAIL**, second fix not accepted. GREEN04 nevertheless executed17 focused
methods with17pass/0fail/0skip, 12:04:30.536→12:05:18.409UTC, exit0. Exact full
log/summary/tree retained under automated/cancelled-leaf-green04-*; not XCUITest.
ONE new source review found no defect in the narrow cancellation delta, but that
cannot override the routed failure. The first failed fix and all older evidence
remain unchanged. Spoken VoiceOver remains unavailable on this Simulator surface.

Source-informed next hypothesis, **not a runtime trace**: covered hub feed cancellation
can publish this unavailable state. If visible-topic metadata starts before the hub
category loader, the ordinary hub category request can supersede that read, then
lose its own publication when the hub task is cancelled. The existing regression
starts the catalog in the opposite order. A deterministic ordering check is needed
before changing ordinary startup coalescing. Explicit user Retry must keep its
existing supersession/cancellation behavior. No probe, timer or new selector added.

Screenshot paths (synthetic originals, no private account content):

- simulator/COMMUNITY-037-03-second-fix-restored-category-still-missing-light-default.png
- simulator/COMMUNITY-037-04-second-fix-back-covered-hub-cancelled-light-default.png

Website comparison remains the sibling official public76043 category-header
observation. No fresh official mutation or hidden/transient-state claim.

## Technical Analysis

Problem: passing loader-cancellation checks still do not cover the actual restored
topic startup ordering. Solution: retain the failed native route and isolate that
ordering before accepting or expanding the fix.
