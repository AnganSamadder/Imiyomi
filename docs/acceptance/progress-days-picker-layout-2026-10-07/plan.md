# Days Studied picker layout candidate

Status: unverified candidate. No build, tests, Simulator session, browser session or installed retest was run for this change. Root owns integration; independent QA owns the active visual lane. Inventory verdicts remain partial.

## Observed failure

Independent QA captured the installed `75fbe38b83c6a7aa58039a8e4fb0a9b82f518800` build in the hermetic `missingCatalog` / `unknownCurrent` scenario, Dark appearance, Accessibility Medium text. The Days Studied void selection `Automatic` splits into `Auto-` and `matic`; the adjacent scene selection `Matcha`, retained day count and coverage caveat remain legible.

Failing-before capture, inspected before editing:

`/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/progress-retained-history-manual-20261007/docs/acceptance/progress-retained-history-manual-2026-10-07/simulator/PROGRESS-014-missingCatalog-days-dark-axm.png`

This is a rendered layout failure, not a label/value contract failure. No label tests were added.

## Bounded repair

`ProgressOverviewView.daysStudiedSection` already offers a side-by-side menu row followed by a full-width stacked fallback in `ViewThatFits`. Menu selections can wrap while the horizontal candidate still fits. At accessibility Dynamic Type sizes, omit that horizontal candidate and use the existing stacked layout so each menu receives the full card width. At ordinary text sizes, preserve the existing horizontal-first adaptive layout.

Only the picker container changes. Preserve the two native menu Pickers, complete option labels, selected values, independent bindings/actions, save/retry behavior, accessibility labels/hints/identifiers and 44-point minimum control height. Do not shrink fonts, truncate labels, cap Dynamic Type or hide semantics. Count, coverage caveat, account-origin text and decorative preview remain unchanged.

Owned paths:

- `apps/ios/WaniKani/FeaturesApp/Statistics/Views/ProgressOverviewView.swift`
- `docs/acceptance/progress-days-picker-layout-2026-10-07/plan.md`

## Pending installed acceptance

After root integrates the candidate, QA should repeat the same hermetic state and Dark / Accessibility Medium setting. Capture the full `Automatic` and `Matcha` selections without word splitting, clipping or overlap; confirm both menus open, announce their current values and retain their independent selection actions. Check longer available options at that setting as well.

Compare ordinary text sizing with the baseline to confirm the side-by-side/default adaptive layout remains intact. Check the stacked menus in Light appearance and other accessibility text sizes, with the recorded count, origin and coverage caveat still visible. QA must report any remaining label-width limit instead of promoting this source candidate to a visual pass.

Primary inventory scope is `PROGRESS-034` (Days Studied visual customization). Neighboring `PROGRESS-016` (metric) and `PROGRESS-036` (account-origin label) are unchanged and require no verdict promotion. `PROGRESS-009` is the empty-state item, not appearance customization; this candidate provides no new empty-state evidence. All four are partial in the baseline inventory.

Static verification is limited to source diff review and `git diff --check`. No UI success, website parity, account-history completeness or retained-history model behavior is established by this candidate.
