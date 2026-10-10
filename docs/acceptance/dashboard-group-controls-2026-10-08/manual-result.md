# Group controls: readable labels and fixture movement

Bounded evidence for `TODAY-018` and `TODAY-017`; both whole IDs remain partial.
Native source `b5f07900b1c1fdeb4c6e2658daaf10f2400d9ac1` imports worker
`658237dda3ca03eda92be599962fde4e0de73d02`. The original split-label baseline and
both failed sizing candidates remain in their separate packets. No earlier
failure has been replaced with a pass.

## Build, admission and automated limits

Root's incremental strict build-only job returned exit 0; its complete quiet log
was empty. Same project/scheme/configuration, owned destination and reused
compatible DerivedData as [the first candidate](candidate-failure.md), with
`-jobs 2`, signing disabled and run ID
`dashboard-group-controls-build-20261008-0241`. No final clean build, full suite
or XCUITest ran. No tests were rerun for this third source. The earlier three
account/isolation passes belong to `e85a7231`, not this source's visual behavior.
The existing movement unit selectors were not run in the strict target.

Built and installed dylibs both have SHA-256
`84d053502b6af47acabd62f3bf3239c396a94a6ba46f4db4a4f235609af0e71d`.
Owned iPhone 17 `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, iOS 26.0.1/build
23A8464. Ordinary hermetic `newUser`, namespace
`dashboard-group-controls-manual-20261008-0232`, retained across every launch.
Actual PID/argv was checked first, then ONLY the three allowlisted process guards
in a separate completed response before input: `WANIKANI_UI_TESTING=1`,
`WANIKANI_NETWORK_DENY_ALL=1`, and `WANIKANI_UI_TEST_RUN_ID` equal to that namespace.
PIDs: 2418 Dark/Accessibility Medium; 2861 Light/Default; 3814 Dark/Default;
4056 Light/Accessibility Medium. No fixture reset, namespace clearing, uninstall,
device erase, service reset or simultaneous worker build occurred.

## Manual Simulator log — October 8, 2026, UTC

Each action used the current visible AX control after inspecting state; scrolls
used the Form's actually exposed Scroll Down secondary action. No offscreen
control, disabled button or coordinate-tap failure was counted as an interaction.
Expected: readable full group names, correct boundaries, movement, saved placement.

| Time / inventory | Appearance / exact steps | Observed result / original screenshot |
| --- | --- | --- |
| 02:42:20 / TODAY-018 | Dark/AX Medium, PID 2418. Today 0 lessons/0 reviews/no upcoming → Customize Today → Form Scroll Down twice. | Complete vertical Move Group Earlier (disabled first) / Move Group Later (enabled); no intra-word split, ellipsis or icon-only pills. [PNG](simulator/TODAY-018-reflow-pass-dark-axm.png). |
| 02:43:13 / TODAY-017 | Same appearance. Click visible Move Group Later for `default-sessionSummary` once; inspect changed group, then Done. | Upcoming now first, Session Summary second; 0/0/no upcoming unchanged. Fixture-local preference write only. [PNG](simulator/TODAY-017-group-moved-dark-axm.png). |
| 02:44:09 / TODAY-017 | Terminate only 2418; relaunch same namespace as PID 2861 Light/Default after guards. | Upcoming remains first and Session Summary second. Visible placement survives app reconstruction. [PNG](simulator/TODAY-017-move-restored-light-default.png). |
| 02:44:37 / TODAY-018 | Customize Today → Form Scroll Down once. | Readable horizontal Group Earlier (disabled) / Group Later (enabled) on the now-first Upcoming group. [PNG](simulator/TODAY-018-reflow-pass-light-default.png). |
| 02:46:54 / TODAY-018 | Two further Form scrolls reveal Session Summary's enabled Group Earlier. Click it once to restore default group order. Four further scrolls, then five further scrolls, inspecting after each (12 total from opening). | At last Community group: complete Group Earlier enabled / Group Later disabled. No disabled action forced or other preference changed. [PNG](simulator/TODAY-018-last-boundary-light-default.png). |
| 02:47:35 / TODAY-017 | Done; verify Session Summary first. Terminate only 2861; same-namespace relaunch as PID 3814 Dark/Default after guards. | Reversed move persists: Session Summary first, Upcoming second, 0/0 unchanged. [PNG](simulator/TODAY-017-earlier-restored-dark-default.png). |
| 02:48:02 / TODAY-018 | Customize Today → Form Scroll Down once. | Full horizontal first-group names and correct disabled Earlier / enabled Later. Done closes sheet without another preference action. [PNG](simulator/TODAY-018-reflow-pass-dark-default.png). |
| 02:49:33 / TODAY-018 | Terminate only 3814; PID 4056 same namespace Light/AX Medium after guards. Customize Today → Form Scroll Down twice. | Full vertical Move Group Earlier / Later; first boundary preserved. [PNG](simulator/TODAY-018-reflow-pass-light-axm.png). |
| 02:50:34 / TODAY-018 | Click owned Simulator toolbar Rotate once. | Landscape, island right: full-height native sheet, readable horizontal group names, visible Done. [PNG](simulator/TODAY-018-light-axm-landscape-island-right.png). |
| 02:51:24 / TODAY-018 | Click Rotate a second time. | **Mismatch:** portrait bezel with island at bottom, but app content retains sideways landscape layout. Not an upside-down portrait pass. [PNG](simulator/TODAY-018-rotation-two-retained-landscape-light-axm.png). |
| 02:55:32 / TODAY-018 | Click Rotate a third time. | Opposite landscape, island left: complete horizontal group names and Done; unchanged fixture order/boundaries. [PNG](simulator/TODAY-018-light-axm-landscape-island-left.png). |
| 02:55:49 / TODAY-018 | Click Rotate a fourth time. | Upright portrait restores half-height sheet and full vertical group names. Done then returns to Today; visible 0/0 and default first group unchanged. [PNG](simulator/TODAY-018-light-axm-portrait-restored.png). |

All original simctl PNGs are 1206×2622, including rotated captures; retain their
actual pixels/orientation rather than editing them. Computer Use also showed the
landscape bezel/content. A screenshot's stored dimensions are not an orientation
pass. All four appearances were inspected in portrait, not every state/appearance
cross-product or another device. No keyboard was relevant to this control family.

## Visual / semantic comparison and remaining checks

Manual comparison against the retained baseline and two failed candidates shows
the repaired full text at AX Medium. Default text retains a horizontal row;
larger portrait text selects the existing vertical adaptation. Action order,
arrow meaning, identifiers, callbacks and first/last disabling stay unchanged.
The label minimum remains 44 points in source; exact runtime hit-region
measurement was not performed. AX exposes one full button name with decorative
image hidden. This is not spoken VoiceOver or a measured contrast audit; disabled
native text is faint. Those checks remain unverified.

The current Info.plist declares Portrait, PortraitUpsideDown, LandscapeLeft and
LandscapeRight. The second rotation's retained landscape is a recorded contract
mismatch with unknown cause; no OS-policy or source-root-cause claim is made.
No orientation setting or platform repair was attempted.

Post-source read-only Helium Computer Use at approximately 02:56–02:57 UTC:
[First Lessons](https://knowledge.wanikani.com/getting-started/first-lessons/)
selected title/URL but blank body/no HTML AX; selected existing
[Item Lists](https://knowledge.wanikani.com/widgets/item-lists/) tab likewise
blank. No reload, profile/security change, owner-account selection or live
customization action. Earlier rendered Item Lists observations remain historical
references, not this recheck. Exact native group controls are a native extension;
no corresponding rendered official customization UI was observed after this fix.
Fresh website comparison is blocked-verification, not excluded or live-verified.
No browser PNG was exported: documented native Computer Use supplies inline
captures but no durable screenshot-file export in this environment. These URL,
time and structure limitations preserve the observation without claiming content.

Independent read-only QA reopened all twelve new originals and the second-failure
original, checked this note/paths/times/privacy and reviewed the narrow b5 source
delta. Result CLEAR; no worker interaction, build or test witness is implied.

Bounded label/movement/reconstruction observations passed. Whole `TODAY-017` and
`TODAY-018` remain **partial**, with website comparison, spoken VoiceOver,
contrast, reverse-portrait contract and broader customization behavior open.
The only mutations were two isolated fixture group-preference moves; final
default order was restored. No owner-account mutation, credential exposure or
unexpected fixture outbound request was observed in this slice. No push occurred.

## Technical Analysis

- Problem: the baseline split/truncated group text; both composite-Label sizing
  revisions produced arrow-only pills in the actual large-text Form.
- Solution: explicit decorative Image plus independently sized Text, with the
  exact Button accessibility label, makes the existing horizontal/vertical fit
  choices readable. SwiftUI internal measurement remains a hypothesis; actual
  pixels and manual movement/restoration establish the bounded outcome.
