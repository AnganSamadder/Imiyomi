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

## Separate retained-content Retry candidate

Independent QA found a second installed UI failure on the same `75fbe38b` baseline. In `refreshReadFailsOnce`, initial retained review counts are 2 / 1 with accuracy 67 / 100. Toolbar Refresh produces a card labeled `Showing the last loaded progress` with `Saved review activity is missing a completion date.`, but no local Retry control. Loaded content remains visible. QA recovered by pressing toolbar Refresh at 07:34:13; that was Refresh, not Retry.

Both failing-before captures were opened before this separate change:

- `/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/progress-retained-history-manual-20261007/docs/acceptance/progress-retained-history-manual-2026-10-07/simulator/PROGRESS-010-refreshReadFailsOnce-error-light.png`
- `/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/progress-retained-history-manual-20261007/docs/acceptance/progress-retained-history-manual-2026-10-07/simulator/PROGRESS-010-refreshReadFailsOnce-error-dark.png`

QA reported no Retry in the loaded-error accessibility inspection, only the toolbar's `Refresh Progress`. No durable AX artifact was supplied; this document records the written observation, not a fabricated AX file. The filenames' `PROGRESS-010` prefix is preserved provenance, not the behavior's inventory ID.

Add an `AppPrimaryButton` labeled `Retry` inside `refreshError(_:)`, invoking the existing `viewModel.refresh()` action. Give it a 44-point minimum height, the distinct identifier `progress-refresh-retry`, accessibility label `Retry Progress refresh`, and a hint explaining retained content. Disable it with the existing `isRefreshing` state; `refresh()` already rejects concurrent requests before starting a fetch. Do not alter ViewModel, repository, snapshot or error lifecycle. The view keeps the loaded values and error intact until an explicit refresh action begins; the existing fetch then clears the old error and retains the snapshot on failure.

This is a separate atomic source candidate after the picker-layout commit, in the same two owned paths. It remains unbuilt and unrendered. Root's existing focused ViewModel checks cover retention/recovery; they do not prove this new button is installed or reachable. No new label tests or test runs were added here.

Pending QA: reset the hermetic `refreshReadFailsOnce` scenario, reproduce the error, then activate the local Retry in Light and Dark. Confirm its distinct accessible button, target size and readable Dynamic Type presentation. Confirm successful recovery removes the error card without losing retained counts/accuracy. During a held refresh, verify only one request starts and repeated taps cannot launch another fetch. If another read fails, retain loaded content and offer the same error-card Retry again. Preserve actual captures and report any missing interaction or AX evidence.

This candidate concerns `PROGRESS-011` (Progress error), `PROGRESS-013` (Progress refresh), and their retained-history failure/recovery checks. It adds no `PROGRESS-010` new-user evidence and does not establish complete review history. All relevant inventory verdicts remain partial; no inventory or evidence index is edited.

## Separate heat-map totals layout candidate

Independent QA captured the `longHistory` fixture's fixed calendar year 2025, Dark appearance, Accessibility Medium text on the same `75fbe38b` baseline. The annual summary shows Reviews 5,577 and Lessons 6, but splits `Reviews` into `Re-` and `views` while both metrics share one horizontal row.

Failing-before capture, opened before editing:

`/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/progress-retained-history-manual-20261007/docs/acceptance/progress-retained-history-manual-2026-10-07/simulator/PROGRESS-028-longHistory-year-dark-axm.png`

The actual layout is `ReviewHeatmapView.totalsView`, not the overview container. Root explicitly expanded ownership to `apps/ios/WaniKani/FeaturesApp/Statistics/Views/ReviewHeatmapView.swift` plus this existing plan. This separate atomic change adds the Dynamic Type environment read and uses the existing vertical label/value layout at accessibility sizes. At ordinary sizes, retain the horizontal-first `ViewThatFits` and its vertical fallback. Do not change `ProgressOverviewView` for this fix.

The same totals helper renders period and locked-selection summaries; both keep Reviews before Lessons, complete formatted counts, full native labels, fonts and accessibility semantics. No computation, time range, selection, navigation, lock/unlock or other action changes. No truncation, font shrinking or Dynamic Type cap. The earlier 811-day account-origin concern was withdrawn because `longHistory` uses an August 2026 clock; no origin repair is made.

Pending installed QA: repeat fixed 2025 / Dark / Accessibility Medium and capture readable `Reviews` with 5,577 and `Lessons` with 6 on separate rows. Check Light appearance, ordinary sizing and the locked day/month summary, preserving exact displayed totals and accessible label/value ordering. Verify selection lock/unlock and period navigation still work. Other accessibility sizes remain unverified until exercised; do not infer a pass from source alone.

Inventory scope is `PROGRESS-028` (monthly and rolling-year modes) and the retained heat-map summary checks under `PROGRESS-014`. Both remain partial. The candidate is unbuilt and unrendered; only source review and `git diff --check` were run. Root owns integration/build and QA owns installed interaction/appearance evidence. No Xcode, Simulator or Helium jobs, new label tests, inventory edits or push were performed here.
