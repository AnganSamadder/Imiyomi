# Today group movement labels

Root approved this bounded implementation. Two candidates failed root's rendered
checks. An explicit-text source candidate awaits root verification.
Base: `793d189dcef99bf3837a41488eb8379cbcd4adaa`.
Branch: `fix/dashboard-group-controls-axm-20261008`.

## Observed problem

I inspected root's original simulator PNG at
`/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/fixture-critical-account-contract-20261007/docs/acceptance/new-user-baseline-2026-10-08/simulator/TODAY-018-customization-group-labels-dark-axm.png`.
In Dark Accessibility Medium portrait, Customize Today shows the group movement
labels split inside "Group". "Group Earlier" also ends in an ellipsis.
Root reports full AX labels; this screenshot establishes a visible layout defect,
not a missing action name or movement/persistence failure.

`DashboardCustomizationView.groupMovementControls` already offers horizontal and
vertical candidates through `ViewThatFits`. The horizontal candidate can compress
its flexible labels, so fitting does not reject the unreadable row.

## Approved design

Keep the current native bordered arrow controls, inherited palette and typography,
8-point spacing, and all existing label strings. No new visual tokens or motion.
These controls arrange Today groups; their arrow direction and Earlier/Later order
remain the visual explanation of the action.

Make the horizontal candidate measure its uncompressed ideal width. When both
labels fit, keep the current two-button row. Otherwise select the existing vertical
candidate, with each button using the available width. Let fallback label height
grow for complete text and wrapping at spaces instead of clipping or ellipsis.
Do not shrink text, cap Dynamic Type, or introduce screen-width breakpoints.

## Acceptance and safety

- At Dark Accessibility Medium portrait, both group movement labels are complete,
  with no intra-word split or truncation. The sheet remains scrollable.
- At a default size where the two labels fit, the horizontal row remains available.
- Keep at least 44-point button heights, existing font/color/style, arrow symbols,
  Earlier-before-Later order, and first/last-group disabled conditions.
- Keep the exact `moveWidgetGroup(group.id, direction:)` callbacks and
  `dashboard-group-move-earlier-<id>` / `dashboard-group-move-later-<id>` identifiers.
- Change no group identity, ordering rules, configuration writes, persistence,
  navigation, focus, runtime, project, or registry code.

Only the group movement region in `DashboardHomeView.swift` and this plan are owned.
The adjacent widget Earlier/Later controls are not part of this repair.

## Root validation after approval

Root owns compilation, Simulator/browser use and any expensive job. No worker
build/test/UI/network operation or DerivedData allocation is authorized.
Compare AXM portrait and a default-size layout, then exercise one enabled group
move, boundary disabling and saved placement after reopening/reconstruction.
Pixels establish label readability; AX state and interaction establish controls.
Spoken VoiceOver is a separate check, not inferred from AX labels.

Existing meaningful neighbor selectors in target `WaniKaniTests` are
`DashboardHomeViewModelTests/test_moveWidgetAcrossGroupsAndMoveGroup_whenReconstructed_preservesPlacement`
and `DashboardHomeViewModelTests/test_moveWidget_whenMovingEarlierAndLater_updatesPersistedOrderAndHonorsBoundaries`.
Do not add static-label bookkeeping tests. These existing tests do not prove
rendered Dynamic Type layout; fresh manual evidence is still required.

This can support `TODAY-018` and neighboring `TODAY-017`, not whole-ID verification.
The movement controls are a native adaptation. Root reports blank fresh Helium
guide pages; no fresh official match or website pixel imitation is claimed.

## First candidate and verification limits

Candidate `3a5bdf94067213cacdacff4833703fd483407586` added
`fixedSize(horizontal: true, vertical: false)` to the horizontal group movement
`HStack` and `fixedSize(horizontal: false, vertical: true)` to every group button
`Label`. That was intended to reject the compressed row and grow fallback text.
Root's manual check disproved that candidate's rendered acceptance. Both existing
candidates and their strings remained.
The action closures, identifiers, disabled conditions, 44-point minimum height,
bordered style and adjacent widget controls are unchanged.

Worker validation is limited to the scoped diff, staged-path review and
`git diff --check`. No compilation, tests, Simulator/browser interaction or
DerivedData allocation was performed. Neither AXM readability nor default-size
row selection is established by these source checks. Root must verify both
layouts and the movement/persistence neighbors before granting bounded credit.

## Failed candidate and revised sizing

Root reports the first candidate was integrated at `e85`, installed with dylib
hash prefix `69754a`, and exercised in PID `99069` with the ordinary new-user
fixture and three strict guard checks. Root opened the half-height Customize
Today sheet and scrolled its Form down twice. Root reports the resulting original
PNG's timestamp as October 8, 2026, 02:31:41 UTC. Its path is
`/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/fixture-critical-account-contract-20261007/docs/acceptance/dashboard-group-controls-2026-10-08/simulator/TODAY-018-candidate-labels-absent-dark-axm.png`.
I inspected that image. The two group controls are narrow, tall pills containing
arrows with no visible label text. Root reports their AX names still contain
Group Earlier/Later. Root also reports three focused tests passed; those results
do not establish readable labels. The original candidate and failure evidence
are preserved, not amended into a passing result.

The source-level sizing hypothesis is that fixing the row's ideal width was not
enough while its labels still allowed horizontal compression. The combination
could retain a narrow, tall ideal label shape instead of requiring full text
width. The screenshot supports that shape mismatch but does not measure SwiftUI's
internal size proposals, so this remains an unverified explanation.

The revised private helper accepts `usesIntrinsicLabelWidth`, defaulting to false.
Only the horizontal candidate passes true, requesting intrinsic horizontal label
sizing. The vertical candidate keeps false so its labels use the available width
and grow vertically. Both candidates retain the existing strings and the row's
uncompressed sizing. No callbacks, identifiers, disabled boundaries, typography,
44-point minimum height, widget movement controls or state code changed.

Root must rerun the same Dark AXM sheet/Form position and a default-size check.
Visible labels plus selection of the vertical fallback at AXM would support the
sizing hypothesis. An arrow-only row, overflow or clipped fallback would rule out
this revision as a repair. Compilation and rendered acceptance are pending; this
worker ran no jobs or UI and grants no acceptance or whole-ID credit.

## Technical Analysis

- Problem: the original labels split and truncated; the first sizing candidate
  and its Label-sizing revision both rendered arrow-only pills in actual AXM.
- Solution: replace only the group button's composite Label with explicit image
  and text sizing, preserving the exact AX name. Root must verify the result.

## Second failure and explicit text candidate

Root reports `9cab5d090c65b6cc6ddb9f0784669bab630efd36` was integrated at
`93deb643`. Its build-only job exited zero, installed/current dylib hash prefix
`3860a72d` matched, and PID `557` passed three separately reported strict guards.
The same Dark AXM sheet and two Form scrolls still produced narrow, tall arrow-only
pills. I inspected the new original PNG, which root timestamps at October 8, 2026,
02:36:42 UTC:
`/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/fixture-critical-account-contract-20261007/docs/acceptance/dashboard-group-controls-2026-10-08/simulator/TODAY-018-revised-labels-absent-dark-axm.png`.
Root reports unchanged Group Earlier/Later AX names and no vertical fallback.
No tests were rerun for that candidate; the earlier three passing focused tests
remain separate and cannot establish this layout. Both failed commits and their
screenshots remain evidence, not acceptance.

This rules out the private Bool on composite Label as a sufficient repair.
It does not establish why SwiftUI's composite label showed no visible text.
The next bounded hypothesis is that direct Text sizing, without composite Label
measurement or presentation, will require the horizontal candidate's full title
width. The group button now uses an explicit 8-point HStack containing the same
arrow Image and Text(title). Only horizontal Text requests intrinsic width; the
fallback Text remains width-flexible and height-growing. The image is decorative
for accessibility, and Button.accessibilityLabel(title) preserves the exact name.
The existing bordered style, callbacks, IDs, disabling, strings, typography and
44-point minimum remain. No model, navigation or adjacent widget code changed.

Root must repeat the exact AXM check and then inspect default-size row selection,
fallback wrapping, button names and disabled boundaries. Visible complete labels
would support this candidate; another arrow-only row would reject it. No worker
compilation or jobs/UI/network operations ran. This is a new hypothesis and source
candidate only, with no accepted claim or whole-ID credit.
