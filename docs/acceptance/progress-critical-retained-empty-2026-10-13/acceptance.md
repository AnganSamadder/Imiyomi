# Critical Items retained-data empty copy

Current canonical integration: the four-file copy/test-selection delta is wired
and the focused native run passed. Six current committed-app manual captures now
verify the scoped copy/rendering/refresh and neighboring Show All checks. The prepared
worker account below is retained as historical preparation, not current results.

Prepared source slice at `5d7cd218f95ac290d3c34d9cf9278bd31d103cb3` on
`feat/progress-critical-retained-empty-20261013`. No compiled or executed test
result, native wiring, current appearance pass, or full parity acceptance is claimed.

## Failing-before evidence and contract

Root's fresh guarded manual sequence retained
`docs/acceptance/subject-adjacent-canonical-active-2026-10-13/simulator/SUBJECT-043-post-practice-burned-list-light-default-36.png`.
The capture belongs to root's canonical packet, not this isolated source checkout.
The Critical Items card says "No items are below 75% correct." even though the
scripted account supplies no lifetime review statistics and retains 32 independent
review events. This manual finding is the failing-before evidence. The original
View also places that sentence in its explicit accessibility label.

`ProgressSnapshot.hasReviewStatisticHistory` is true only when the supplied
statistics array is nonempty. It does not distinguish unavailable statistics from
a successful empty production response. True does not establish complete coverage.
Critical Items omit hidden statistics and statistics without loaded subjects.
Neither an empty list nor this flag establishes account-wide health.

Approved empty copy:

- No supplied statistic history: "No retained review statistics are available to identify Critical Items."
- Supplied history, but no displayable Critical Items: "No Critical Items are available to display from retained statistics."
- Populated lists: no empty-state copy; existing rows, percentages and order remain.

Recent Unlocks and Burned Items retain their existing empty sentences and
assignment-backed lists. Retained Review counts and period percentages remain
independent of lifetime statistics. No account seed, model schema, endpoint,
persistence, practice write, filtering or navigation change belongs to this slice.

## Prepared policy and tests

`ProgressItemListEmptyMessagePolicy.message(for:snapshot:)` is a pure optional
message policy in the existing Progress presentation Support file. Nil means rows
are populated, so an empty state is not applicable. A missing snapshot uses the
conservative no-statistics wording; it never invents measured emptiness.

The test was added before the policy implementation in the existing
`ProgressOverviewViewModelTests.swift` file. There was no existing pure item-list
copy seam at baseline. Calling the new symbol before it existed would produce a
compile failure, not behavioral RED. No job, parser or test runner was invoked;
the manual failure above must not be relabeled as an executed unit-test RED.

One Swift Testing parameterized method covers five model-policy cases:

1. No statistics with 32 retained events: no-statistics copy, retained counts and
   available period percentage remain intact.
2. New user: no-statistics copy without a fetch-failure claim, and the existing
   Level 1 not-started presentation remains intact.
3. A high-percentage statistic: history is present, but no Critical Item is shown.
4. A genuine sub-75 statistic with its subject: the actual model supplies its row
   and percentage; the policy returns nil instead of empty copy.
5. A sub-75 statistic without a matching loaded subject: history remains present,
   but the empty copy makes no healthy-account or complete-coverage claim.

Suite: `ProgressCriticalItemsEmptyMessagePolicyTests`.
Method: `test_emptyMessage_modelStatistics_distinguishesRetainedDataAndVisibleRows(scenario:)`.
Five cases are prepared, not executed passes. Root owns test selection/registration
and the permitted native execution lane.

## Root-owned View wiring

The existing `ProgressOverviewView.itemListCard` already calls its empty-state
renderer only when `viewModel.items(for:)` is empty. Root should compute one
message there from:

```swift
ProgressItemListEmptyMessagePolicy.message(
    for: configuration.category,
    snapshot: viewModel.snapshot
)
```

Use that same returned message for visible `Text` and the explicit accessibility
label. If it returns nil, do not render an empty-state message. Do not keep the
old unconditional Critical sentence in a second accessibility path. Keep all
theme labels, identifiers, nonempty rows and Show All behavior unchanged.

The current Show All sheet exposes returned-row counts, row percentages and an
ordering explanation; it does not use the false healthy-account sentence. No
sheet expansion is required for this bounded fix. Dashboard's category link and
retained period summaries remain unchanged.

## Remaining acceptance

Root must inspect the complete delta, integrate the View call, execute the focused
parameterized method and relevant neighbors, and read actual result trees before
recording any pass. Native copy and accessibility readback need new guarded
Light/Dark Default and Accessibility Medium observations. Spoken VoiceOver remains
a separate permitted physical-device gate. Historical screenshot 36 proves the
old failure, not the new policy's rendering or any full Progress/Subject parity.

Worker scope is exactly the Support policy, the existing ViewModel test file and
this acceptance document. No canonical files, AppContainer, project, registry,
GUI, network, device, account store or original review/source worktree were changed.

## Technical Analysis

- Problem: one unconditional Critical empty sentence implies a measurement that
  the existing public fields cannot establish.
- Solution: prepare conservative retained-data copy at the public model-policy
  seam and focused tests; root retains UI integration and executed acceptance.

## Canonical focused verification — October 13, 2026

Root inspected the complete four-file delta at parent `ba3aba58` and wired one
policy result into both visible Text and the combined accessibility label. The old
unconditional healthy-account sentence was removed. Nonempty rows, Show All,
filtering, retained activity, fixtures and persistence were not changed.

`native-tests/summary.json` and `native-tests/tests.json` are the exact native
result-tool exports. The sole owned run `progress-critical-empty-native-20261013-01`
used iPhone 17 / iOS 26.0.1 (23A8464), FF33FE88-60B0-40DE-AAC0-3DF48DC89FDF,
StrictFixtureAudit, deny-all fixture test host and its own reset-only test namespace.
The pipeline exited 0. Actual result: Passed, six selected methods, eleven
argument-expanded executions; zero failures, skipped or expected failures. The
five policy cases all executed. Four retained-activity neighbor methods include
one two-case parameterized method, and one actual scripted-account root-coherence
method passed. These are domain/ViewModel/root tests, not manual Simulator checks.

Exact result times: 2026-10-13T13:22:25.157Z–2026-10-13T13:33:40.759Z.
Complete log and result trees were read. Existing FirstLessons redundant-#require
compiler warnings are preserved in `native-tests/build-and-test.log`; no warning
was hidden or treated as a new copy-policy failure. No executed unit RED is claimed.

## Official rendered reference before manual follow-up

Helium Incognito, read-only Computer Use, October 13 approximately 13:40–13:41 UTC:
https://knowledge.wanikani.com/widgets/item-lists/ . Public page, no account needed.
The guide renders the under-75% threshold, lowest-to-highest critical ordering,
ten-item summary, Show All details, 30-day recent lists and themed empty illustration.
Retained original JPEG pixels:

- `website/PROGRESS-006-official-guide-critical-condition-example-pre.jpeg`:
  public Critical Condition Items example with 19 rows, percentages 14%–57%.
- `website/PROGRESS-006-official-guide-recently-burned-empty-example-pre.jpeg`:
  public Recently Burned empty illustration, NOT a Critical empty account state.

The official unavailable-statistics state was not exposed by this guide. Native
wording explicitly describes retained evidence instead of asserting account health;
this is a conservative semantic adaptation, not observed official failure copy.
No live account, widget edit, lesson/review, note, setting or other mutation occurred.
Native four-mode rendering/AX follow-up and post-native comparison are now retained
in simulator/manual-log.md, comparison.md and capture-metadata.json. This bounded
copy defect is verified; PROGRESS-006 and adjacent whole requirements remain partial.
