# COMMUNITY-017 — post-test manual input blocked

October11,2026, approximately23:40–23:42UTC (7:40–7:42PMEDT).
Committed app source c28e50a5, evidence-only870f7bdd. Native03 strict test build
and installed debug both hash51fec4aa406dde5750ee805742e9fcea75f55f9b4aafaf15b2f02c7f9b6cc971.
The earlier app-only Debug hash91389 is historical, not this installed build.
Owned iPhone17/iOS26.0.1/23A8464/67109, portrait, retained Light/default large.

Native tests had completed exit0. Earlier manualPID94666 was no longer present
after the normal test install/run. Root launched the currently installed app with
the unchanged2005 namespace and all original UITesting/FixtureAccount/authenticated/
communityLoaded/readback/hold-first/locale selectors, no reset. NewPID12745;
filtered process check confirmed UI_TESTING1/NETWORK_DENY_ALL1 and exact namespace
community017-readback-20261011-2005-01. No other environment was exposed.

Owner explicitly confirmed Mac unlocked/owned Simulator visible. Computer Use
returned the restored Topic1003, original Post1 body and topic-metadata editing
unavailable. AX exposed only Simulator toolbar/window/menu, not the app subtree.
Root performed the exposed window Raise action: no visible viewport/AX change.
The subsequent intended drag(448,1210)→(448,645) returned
`Computer Use server error -10005: noWindowsAvailable`. No post-action viewport
or delivered drag is established; this is an input-provider boundary, not proof
that the app ignored a delivered scroll or that its ScrollView is defective.

Original capture `simulator/COMMUNITY-017-05-strict-post-native03-input-boundary.png`
was exported read-only after those attempts. It records the synthetic unchanged
viewport, not a successful gesture. No editor, Save, Reconcile, Retry, accepted
reader, next Original or mutation interruption journey occurred. No fresh
dark/AXM/VoiceOver/keyboard/orientation or official website observation is claimed.
Prior Helium comparison remains in website-observation.md; current code only
changed test error propagation, not product layout since fd4.

Manual status: blocked-verification, exact noWindowsAvailable/appAX absence.
Native model/factory18 pass separately; whole COMMUNITY-017/041 remain partial.
No provider rescue, new device, service reset, erasure, uninstall, live write or
credential exposure. Storage/publishing barriers are resolved; remaining current
manual blocker is not hidden by the successful tests or accepted PR153.

Technical Analysis: the rebuilt strict app restores the same guarded topic, but
manual input cannot be delivered through the permitted Computer Use surface.
No product correction is justified by that error. Preserve this boundary while
continuing independent ready implementation/integration work.
