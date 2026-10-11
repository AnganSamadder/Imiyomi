# COMMUNITY-017 — same-fixture relaunch and independent input control

October11 2026,20:21–20:27 UTC. This is a bounded diagnostic continuation,
not accepted-edit or whole-feature acceptance. No product code changed.

Installed source fd4fc389; actual installed debug SHA256 rechecked as
91389d57d0006b152be3013ea5f456cafb6d22832dc3e60ba779bb3bc55846d1. Sole owned
device67109B9F-D2FE-42FD-83E0-92AAE86306DD, iPhone17/iOS26.0.1 (23A8464),
portrait. Read-only Simulator queries at the end returned appearance `light`
and content size `large`. Same namespacecommunity017-readback-20261011-2005-01.

## Same-store lifecycle check

Root terminated only owned WaniKani PID89202 and relaunched the same installed
app with the exact prior UITesting/FixtureAccount/authenticated/communityLoaded/
readback/hold-first selectors and locale. No reset selector, reinstall, device
restart, service action or new store was used. Both lifecycle commands exited0;
newPID94666. Filtered process inspection confirmed UI_TESTING1,
NETWORK_DENY_ALL1 and the same run namespace, without printing other environment.

Computer Use observed restored Community Topic1003, its original plain Post1
body and metadata-editing-unavailable explanation. This proves a bounded saved
navigation restoration only, not accepted content persistence. An actual drag
(454,1205)→(454,650), followed by fresh AX/pixels, still produced no content
movement. The app AX subtree remained absent. The relaunch did not repair entry
to the Post1 editor.

## Independent built-in Settings control

Only Computer Use performed UI actions. Root used Simulator Home and opened the
built-in Settings app through SpringBoard's exposed AX button. One stale toolbar
index during home navigation opened Fitness instead; its Welcome screen was
observed, no Continue/account/health control was used, and root exited with the
fresh verified Home target. This attempt has no validation credit.

Built-in Settings restored its prior Accessibility page and exposed native AX
content, unlike WaniKani. No preference values were changed. `scroll(35,'down',1)`
left its large Accessibility introduction and first rows in the same position.
Its container then exposed the documented secondary `Scroll Down` action. Root
performed that action; fresh pixels/AX showed the introduction offscreen and
Hearing, Speech, Accessories and General rows now visible. Original diagnostic
capture: `simulator/COMMUNITY-017-03-built-in-accessibility-scroll-control.png`.
Root performed the exposed `Scroll Up` to restore the original viewport.

This distinguishes a working native accessibility scroll action from a wheel
input that produced no movement, in an independent app. It does not prove the
cause of WaniKani's missing AX subtree, that its ScrollView is defective, or that
all touch delivery is broken. A direct owner scroll remains the missing control.
No device/host accessibility setting, service or unrelated device was changed.

## Return to the fixture

Home→Spotlight→public app-name `WaniKani`→exact installed-app Top Hit used exposed
AX controls, not a website result. No external result was activated. Manual app
resume returned to Topic1003. Fresh WaniKani AX still exposed only Simulator
controls. A coordinate Done tap with duration200ms dismissed Community; the
subsequent screenshot verified Today after the transition. A Settings-tab tap
with duration200ms then a fresh screenshot verified native Settings. No settings
or mutation controls were activated. Original final capture:
`simulator/COMMUNITY-017-04-fixture-settings-restored.png`. The guarded PID94666
remains running there for the owner's direct scroll check.

## Gates and resource state

No tests/builds ran this continuation. Native18 methods remain unexecuted; prior
exit75 interruption is not a test failure or RED. Free disk fluctuated from
2275348KiB at entry to1019028KiB at the final check with no owned Xcode job.
No cleanup or native retry was attempted. Usage23%, no workers or other UI leases.

No editor, Save, Reconcile, Retry, accepted readback, new Original, or mutation
relaunch boundary was exercised. No new dark/Accessibility Medium/VoiceOver gate
or official website state was observed this continuation; the preceding Helium
reference remains linked in `website-observation.md`. Whole COMMUNITY-017/041
remain partial. All prior history, fixture stores, MVP and parked guardrails are
preserved; no push, live mutation or credential exposure.

Technical Analysis: same-fixture app relaunch preserves the topic but does not
restore drag scrolling. An independent Settings accessibility scroll succeeds
while wheel input does not. This narrows the input investigation without a
justified product correction; manual editor entry and storage headroom remain
verification blockers.
