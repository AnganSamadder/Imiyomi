# Today group movement labels

Root approved this bounded implementation. Source changes are prepared; rendered
acceptance remains pending root verification.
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

## Source change and verification limits

The horizontal group movement `HStack` now uses
`fixedSize(horizontal: true, vertical: false)` so its compressed labels cannot
make it appear to fit. The group button `Label` uses
`fixedSize(horizontal: false, vertical: true)` so the vertical fallback can grow
to display wrapped text. Both existing candidates and their strings remain.
The action closures, identifiers, disabled conditions, 44-point minimum height,
bordered style and adjacent widget controls are unchanged.

Worker validation is limited to the scoped diff, staged-path review and
`git diff --check`. No compilation, tests, Simulator/browser interaction or
DerivedData allocation was performed. Neither AXM readability nor default-size
row selection is established by these source checks. Root must verify both
layouts and the movement/persistence neighbors before granting bounded credit.

## Technical Analysis

- Problem: compressible labels allow the horizontal fit candidate to remain even
  when its words split and truncate.
- Solution: measure the row without compression and let the existing vertical
  fallback display complete labels, without changing movement behavior.
