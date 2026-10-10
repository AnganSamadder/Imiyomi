# Intrinsic composite-label revision: same rendered failure

Native `93deb643b6524a6f285cc171dc609efd3d9520cd`, imported from `9cab5d09`.
Independent narrow source review found no static defect; no runtime pass was
inferred. Root's incremental strict build returned exit 0 with an empty complete
quiet log. It reused the same root-owned DerivedData and destination as the
[first candidate](candidate-failure.md), using run ID
`dashboard-group-controls-build-20261008-0235`, `-jobs 2`, signing disabled and
`-quiet build`. No tests were rerun; the earlier three account/isolation passes
remain evidence for their earlier app source, not this revision's layout.

`TODAY-018`, October 8, 2026, approximately 02:35–02:37 UTC. Same owned iPhone 17,
iOS 26.0.1/build 23A8464, portrait, Dark/Accessibility Medium and ordinary
`newUser` namespace `dashboard-group-controls-manual-20261008-0232`.
Root installed the new build; built/installed dylibs both match SHA-256
`3860a72d5746964654b1aea3c8f96fe565b2a9d41e955d5e834c236f4f230c42`.
Actual PID 557/argv then ONLY the three admission guards were checked in separate
completed responses before input. Previous namespace and source/evidence remain.

Manual replay: click visible Customize Today after relaunch; inspect its
half-height Form; invoke exposed Scroll Down twice, resolving current AX each
time. Expected complete group labels in a vertical fallback. Observed the same
narrow, tall arrow-only visible pills. AX still exposes Group Earlier/Group
Later, not the fallback's Move Group Earlier/Later titles. No group movement or
setting was performed. Preserve the [original second failure](simulator/TODAY-018-revised-labels-absent-dark-axm.png),
captured 02:36:42 UTC, 1206×2622. No successful Default/Light, movement,
restoration, spoken VoiceOver or website comparison check is credited.

Result: partial; the second candidate is not accepted. The next candidate
must test a materially different sizing seam. No live account mutation,
credential exposure, external fixture request or device/service reset occurred.

## Technical Analysis

Intrinsic sizing on the composite Label was insufficient in the actual Form.
The next source hypothesis applies sizing directly to explicit Text, preserving
the title and arrow plus existing actions. Neither measurement explanation has
been established as SwiftUI's internal cause; visible readability determines
the next candidate's acceptance.
