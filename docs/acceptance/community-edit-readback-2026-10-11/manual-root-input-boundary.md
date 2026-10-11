# COMMUNITY-017 — neighboring input check and build stop

October11 2026, approximately20:12–20:16 UTC. Installed source fd4fc389,
debug SHA25691389d57d0006b152be3013ea5f456cafb6d22832dc3e60ba779bb3bc55846d1,
iPhone17/iOS26.0.1 (23A8464), portrait, Light/default text. Same guarded
PID89202/namespacecommunity017-readback-20261011-2005-01; no fixture reset.

Root resumed Computer Use after the independent manual lease was released.
The app AX subtree remained unavailable. Topic1003/Post1 still appeared at the
bottom, with Edit offscreen. Root opened the host I/O menu read-only. Escape did
not reliably dismiss its exposed menu; an attempted coordinate tap for Show Top
Replies therefore has no verified target/action result. The exposed menu Cancel
action dismissed it. The resulting screen was Today, not the topic. Do not credit
this as successful Top Replies interaction or an intentional Done tap. Screenshot
`simulator/COMMUNITY-017-02-after-menu-cancel.png` records that state.

Actual neighboring checks against fresh window pixels:

- Today upward drag(518,1270)→(518,650): no visible content movement.
- Settings tab click(598,1533): first capture showed the selection transition;
  a subsequent screenshot showed Settings. Taps therefore reach at least this
  native control. No app setting was changed.
- Settings wheel down2 at(444,1105), then up2 at(448,1100): neither visibly moved
  the header or first cards. This does not isolate the fault to Community.
- Host Features/Device menus inspected read-only and dismissed using exposed
  Cancel actions. Host Window→Fit Screen applied to the owned window only; no
  device appearance, text size, account, service or fixture setting changed.

The owner was asked to try one direct Settings scroll, without changing settings
or resetting the Simulator. Response pending. Input delivery versus a shared app
scrolling defect remains unknown. No editor, Save, Reconcile, Retry or accepted
readback was reached. Accessibility semantics and VoiceOver remain unverified.

## Focused native build preparation — interrupted, zero tests

Committed tests/configuration at ffdc4700; later b4539207 added documentation only.
Root ran the existing strict scheme's build-for-testing, jobs1, parallel testing
disabled, automatic package resolution disabled, using the sole compatible
DerivedData and owned destination67109. Explicit process environment supplied
UI_TESTING1/NETWORK_DENY_ALL1 and fresh namespacecommunity017-native01-20261011-2015;
the corresponding Xcode build-setting run ID was also explicit. This operation
did not launch tests or replace the currently installed manual app.

Free space dropped from2240648KiB at launch to1448064KiB, below the existing
1572864KiB stop floor. Root sent Ctrl-C to owned session29139. A subsequent
exact-PID INT found PID92651 already gone; session ended exit75. Complete output
contains `** TEST BUILD INTERRUPTED **`, not a source test failure. Final measured
free space1200492KiB. No automatic retry, clean, removal or cache purge performed.
All288 output lines were read and retained as
`native-integration01-build-interrupted.log`. Executed tests:0; no macro/typecheck
or integration acceptance is inferred from the interrupted preparation.

Remaining actual focused execution: seven projection methods, six admission
methods, two root-factory methods and three readback-refresh lifecycle methods.
Manual readback, four-mode/VoiceOver/keyboard and final official comparison gates
remain open. COMMUNITY-017/041 are partial; no new inventory verdict or exclusion.

Technical Analysis: readback implementation builds as an app, but manual editor
entry is blocked by unresolved scrolling/input behavior across three screens.
The test preparation was deliberately interrupted at the disk safety floor,
before execution. Neither boundary justifies product changes or parity credit.
