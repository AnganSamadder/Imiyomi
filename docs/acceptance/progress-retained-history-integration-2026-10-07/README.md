# Retained-history integration checks

Baseline product `75fbe38b83c6a7aa58039a8e4fb0a9b82f518800`, final bounded
product `7183dfd40ff25b15d9427aa3ebe5212d8846f0f0`, branch
`fix/progress-retained-history-integration-20261007`, base main `784e61d3`.
The prepared Progress and Today repairs, committed-read isolation follow-up and
closed manual diagnostics are integrated. Baseline and post-fix manual packets
and exact-midnight manual packets are preserved below. These are scoped checks,
not full Progress acceptance. None of the inventory requirements is promoted
to verified.

## Technical Analysis

**Problem:** Progress discarded accepted local activity while requesting obsolete
remote Review history. Missing catalog data could hide known counts or invent
question shape. Today converted checked local-read failures into zero activity.
Independent review also found unsaved inserts and edits leaking into what the
new API called committed history.

**Solution:** Project immutable saved review facts through a checked, isolated
read context; preserve count/date facts while withholding accuracy only for a
period lacking question details. The UI explains retained-local coverage, keeps
loaded counts on refresh failure and requires explicit complete coverage before
calling an empty level-one cache a new user. Today consumes the same checked
API. The diagnostic fixtures construct no production persistence or transport.

## Source and focused evidence

Prepared Progress commits were imported as `6131e49e`, `e6f9fd0b`, `3103599a`;
Today as `a85601eb`, `7c67ccbd`, `f5f0f2f6`; committed-read isolation as
`1a84dcc7`, `9e57de40`; diagnostic composition and contracts as `75fbe38b`.
The original author dates and source/evidence commits remain preserved.

The [Progress Core packet](../progress-local-activity-repair-2026-10-07/README.md),
[Today packet](../today-checked-activity-2026-10-07/README.md) and
[committed-read follow-up](../progress-committed-history-2026-10-07/README.md)
retain complete actual behavioral RED/GREEN logs and their limits. Root read
every output. Independent source/evidence review found the committed-only issue;
the follow-up's three failing contracts became three passing contracts. Its
nearby gate passed six XCTest tests and twenty Swift Testing declarations.
Those are OS-network-denied macOS Core checks, not iOS/manual evidence.

The first root command selected a nonexistent scheme and exited 65. Its
[complete output](focused-build-test-01.log) is a setup error, not behavioral
RED and not a test execution. The corrected StrictFixtureAudit command executed
seven methods across fourteen cases, all passing, with no skips or expected
failures. Read [complete quiet output](focused-build-test-02.log),
[generated summary](focused-summary-02.json) and [test tree](focused-tests-02.json).
This run preceded the committed-read follow-up import; the hermetic probe graph
does not use that production component.

On committed `75fbe38b`, the neighboring run repeated those cases plus the two
new-user methods and strict-root, ordinary active-reader and high-workload
Progress methods. Twelve distinct methods across nineteen cases passed, with
zero failures, skips or expected failures. Read [complete output](neighbor-build-test-03.log),
[generated summary](neighbor-summary-03.json) and [tree](neighbor-tests-03.json).
Its recorded execution interval is 07:07:07.881–07:07:29.863 UTC on October 7.
The strict host exercises fixture factories and fails on production dependency
construction; the new root contracts also assert no external requests or mutation
records, including rejected prewrite selectors.

The committed Debug build exited zero; [complete quiet output](committed-build.log)
is empty. The built dylib SHA-256 is
`dfec9f86792daf66109ca6197a8c972b691e2fa6d0ff8069376e3f5133df4a9a`.
Root installed this product on the assigned manual iPhone 17/iOS 26.0.1 device.
Manual QA must independently read back the installed hash and actual process
guards before interaction. Installation is not manual testing.

## Website, manual and remaining limits

### Bounded UI follow-up and installed retest

Independent baseline QA found three concrete presentation/recovery gaps: the
Days Studied `Automatic` menu selection split at Accessibility Medium, retained
refresh failure offered no card-local Retry, and annual heat-map totals split
`Reviews` beside 5,577. The imported source candidates are `b16db07d`,
`bb4358cd` and `a638abef` (worker originals `2f3dffd8`, `0d792e78`,
`436e3cdc`). Accessibility sizes now use existing full-width stacked layouts;
ordinary adaptive layout and semantics remain intact. The Retry invokes the
existing guarded refresh action. Independent source/failure-evidence review
found no actionable issues. The installed interactions are recorded separately
in the post-fix packet below.

On committed `a638abef`, the two retained-history test classes plus the strict
root-factory isolation neighbor passed eight methods / fifteen executions,
with zero failures, skips or expected failures. The exact [complete quiet
output](ui-neighbor-04.log), [summary](ui-neighbor-summary-04.json) and
[test tree](ui-neighbor-tests-04.json) were read. The run used the same assigned
test Simulator, serial execution, three fixture process guards and a unique
`progress-retained-ui-neighbor04-20261007` namespace. The selected classes were
`FixtureProgressRetainedActivityTests`, `ProgressRetainedActivityPresentationTests`
and `RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()`
in `WaniKaniIntegrationTests`, using `WaniKani-StrictFixtureAudit`.
These checks do not prove rendered layout or button/menu interaction.

The follow-up Debug build exited zero with an empty [complete output](ui-committed-build.log).
Built and installed dylib SHA-256 is
`8e3ede9244e82dcc7c571ab9f71229fcf05dc4d3d66bb274ec88a825af6eb722`.
Source is committed `a638abef`; later baseline evidence import `d1eb6174`
changes no product code. Root installed it on the same manual device and
preserved the previous `75fbe38b` bundle in ignored local operational storage.
Independent QA exercised this exact installed product; no visual pass is inferred
from build, installation or source review.

The [39-capture baseline](../progress-retained-history-manual-2026-10-07/README.md)
preserves exact interactions, three defects, appearance boundaries, the one
guard-inspection sequencing exception and incomplete final Helium rendering.
It is evidence on `75fbe38b`, not a retest of these fixes. Long history has its
own August 2026 clock; a withdrawn January 2025 origin inference is not a defect.

The [20-capture post-fix packet](../progress-retained-ui-manual-2026-10-07/README.md),
evidence original `9ebc7122` imported as `40ce4a7f`, records card-local Retry in
Light/Default, Dark/Default and Dark/Accessibility Medium. It preserves the same
2/1 counts and 67%/100% accuracy after recovery. Both Days menus accepted
independent choices and restored them; annual 5,577/6 labels are readable in
sampled appearances. Day/month locks, explicit Unlock and empty-month restoration
also have exact manual steps and limits. Independent evidence review read the
complete report and all twenty images, finding no actionable discrepancy or
sensitive content. The two changed Days previews are valid; a withdrawn batch
reading error established no app defect. Whole-tree Heat Map traversal and
spoken VoiceOver remain unverified. The public Heat Map post-check rendered its
header and article semantics, but not fresh lower illustrations; Correct
Percentage's final body was blank. No appearance cross-product or whole-ID pass
is inferred.

Executed from the feature-worktree root (not equivalent commands or a full suite):

```sh
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=progress-retained-ui-neighbor04-20261007 xcodebuild test -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -destination 'platform=iOS Simulator,id=67109B9F-D2FE-42FD-83E0-92AAE86306DD' -derivedDataPath .local/project-ops/progress-retained-history-20261007/DerivedData -resultBundlePath .local/project-ops/progress-retained-history-20261007/ui-neighbor-04.xcresult -parallel-testing-enabled NO -only-testing:WaniKaniIntegrationTests/FixtureProgressRetainedActivityTests -only-testing:WaniKaniIntegrationTests/ProgressRetainedActivityPresentationTests '-only-testing:WaniKaniIntegrationTests/RootFactoryScenarioIsolationTests/strictHostAdmitsOnlyTheActualFixtureRootGraph()' -quiet > docs/acceptance/progress-retained-history-integration-2026-10-07/ui-neighbor-04.log 2>&1
env WANIKANI_UI_TESTING=1 WANIKANI_NETWORK_DENY_ALL=1 WANIKANI_UI_TEST_RUN_ID=progress-retained-ui-build-20261007 xcodebuild build -project apps/ios/WaniKani.xcodeproj -scheme WaniKani-StrictFixtureAudit -configuration Debug -destination 'generic/platform=iOS Simulator' -derivedDataPath .local/project-ops/progress-retained-history-20261007/DerivedData -quiet > docs/acceptance/progress-retained-history-integration-2026-10-07/ui-committed-build.log 2>&1
```

### Exact-midnight calculation and manual diagnostic

The [boundary packet](../progress-period-boundary-2026-10-07/README.md) preserves
one actual Core RED with two assertion failures, the identical GREEN and nearby
seven XCTest methods / thirteen retained-activity cases. Root read its complete
logs. Source `9798eaf0` (worker `8f56dbc3`) uses inclusive start / exclusive end,
without changing date-range construction, storage or question-shape calculation.
Independent source/evidence review found no actionable issues.

Root's `7183dfd4` adds the closed dependency-free `midnightBoundary` diagnostic
and one actual-root contract. Its two events are precisely at fixed UTC day
start and one second earlier. On this committed source, the same two retained
test classes plus strict-factory neighbor passed nine methods / sixteen
executions, zero failures/skips/expected failures. The new method is explicitly
present and passed in the [complete tree](midnight-neighbor-tests-05.json);
read the [complete output](midnight-neighbor-05.log) and
[summary](midnight-neighbor-summary-05.json). The serial fixture-guarded command
is the UI-neighbor command above with namespace
`progress-retained-midnight-neighbor05-20261007`, result bundle
`midnight-neighbor-05.xcresult`, and output `midnight-neighbor-05.log`.

The Debug build used the same build command above with namespace
`progress-retained-midnight-build-20261007` and output
`midnight-committed-build.log`. It exited zero with [empty complete output](midnight-committed-build.log).
Dylib SHA-256 is
`0bfa04e396eed57d5b975158442b0eeaa232317ac1e321b9fadc8bf9a15b50b8`.
Root installed it on the assigned manual device and retained the previous
`a638abef` bundle in ignored local storage. The committed-product manual
boundary check is recorded in the [eight-capture packet](../progress-midnight-manual-2026-10-07/README.md),
original `10132258` imported as `6e714d12`. QA independently verified the installed
hash and each launch's guards before interaction. Current 1/50% and previous
1/100% survived Refresh, tab return and same-namespace reconstruction in
Light/Default, Dark/Default and Dark/Accessibility Medium. Added All Time retained
2 reviews and restored its configuration; Days remained 2. January's heat map
showed 2 reviews/0 lessons in Dark/Accessibility Medium. Process scroll position
returned to the top, not a restoration pass. Root read the complete report and
reopened comparison/All Time images. Independent evidence review read the full
report and all eight original-resolution images, finding no actionable
discrepancy or sensitive content.
Fresh Helium W1/W2 attempts resolved their public URLs but rendered blank bodies,
so no fresh visual-comparison credit is granted. This remains a native
calendar-derived comparison, not website previous-24-hour equivalence or
ordinary-account coherence.

Root observed four public official guides through Helium Computer Use, with
inline rendered screenshots and [durable URL/structure/limit notes](website-observations.md).
No authenticated owner tab was selected or mutated. The [acceptance plan](plan.md)
requires five diagnostic histories, error/Retry, reconstruction, applicable
existing calendar states, Light/Default, Dark/Default, Accessibility Medium and
representative accessibility checks. The three linked manual packets distinguish
completed samples from remaining website, accessibility and appearance limits.

PROGRESS-007/009/010/012/013/014–017/022–024/028–030/035/036 and TODAY-012/017/029
remain partial. Local retained events cannot prove complete remote history,
production disk/process recovery or complete accuracy coverage. Calendar-yesterday
and website previous-24-hour semantics remain a separate open Today concern.
No full clean build/suite, spoken VoiceOver, responsive website acceptance,
exclusion or complete parity is claimed. No live account mutation or credential
access occurred. This integration has not been pushed or submitted as a PR.
