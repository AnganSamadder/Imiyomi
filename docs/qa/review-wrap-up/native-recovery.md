# Whole-subject review batches and recovery

This slice starts from wanikani-mobile accepted main `4db1f0f`. Product source
`d27f3d2` replaces misplaced wanikani-app PR #5. The misplaced PR and preserved offline requirements, patches and screenshots
are reference evidence; their test passes do not validate this implementation.
No active dependency on a stale checkout or old PR URL remains. No Android or CI changes were imported.

## Behavior

The [November 10 ten-item boundary fix](ten-item-boundary.md) supersedes the
started-only activation behavior below. The recovery evidence here remains historical.

The real 10-review control selects whole subjects. With no graded work it takes
the next ten distinct subjects using the existing serving order and completes
both required sides. With started work it finishes those subjects and preserves
the current question. Canceling or enabling the control preserves input,
feedback, history, Undo, queue order, random state and retry countdowns. Wrong
answers retain the normal retry policy. The separate timer mode remains intact.

The selected assignment boundary persists with the session. After accepted
saves, Next returns to Today; its navigation signal is consumed so another batch
can make the same transition. Completion copy does not claim every available
review has finished.

Pending answers retain their original availability timestamp and SRS stage.
Restoration checks frozen queue intervals before pruning or writing recovery
state. Missing or changed actionable assignments fail visibly while preserving
the saved session and journals. Accepted and uncertain completed journals remain
recoverable without blind reposting. Legacy completed answers enter uncertain
reconciliation directly, without an intermediate prepared mutation.

Accepted local finishing remains available during cooldown. Its atomic snapshot,
Wrap Up boundary and error fallback retain the original deadline; shorter rate
limits cannot shorten it. Further study requires an interval check after expiry.
Only finalized current feedback with matching accepted stage history is treated
as history when the same assignment becomes due again.

## Current-repository verification

The coordinated lane uses an isolated iPhone 17 Simulator on iOS 26.0.1
(23A8464), synthetic accounts, isolated credentials/storage and denied transport.
The owner's Simulator and phone are untouched.

- Baseline `red04`: three whole-batch regressions failed on accepted production.
- Baseline `red06`: five stale-interval and legacy-migration regressions failed.
- Before the final boundary fixes, `review-red07` ran 33 methods: 28 passed,
  five failed. It reproduced missing assignments, journal-inferred membership
  outside the batch and lost deadlines in atomic/boundary snapshots.
- Before the deadline-floor fix, both local-finalization error regressions in
  `review-red08` failed, covering a generic storage error and a shorter 429.
- At `d27f3d2`, `review-green04` passed 66 focused methods, zero failed/skipped,
  through `Scripts/test.sh`. The gate accepted matched run IDs, denied transport,
  bundle identity, expected counts and absence of runtime warnings.
- At the same source, `storage02` passed the real in-memory SwiftData
  insert/update/legacy-nil roundtrip through the same wrapper in a Core-only
  normal host. A test URLProtocol denies unexpected requests. Production
  construction guards remain unchanged.

An earlier 82-method run passed XCTest but failed its safety wrapper because an
existing fixture-isolation diagnostic deliberately validates a forbidden review
request. Its marker and result remain retained. Positive acceptance ran under a
fresh ID without that deliberate policy violation; the guard was not relaxed.

The older 43-method queue suite failed 15 methods on both accepted main and the
candidate. Ten failing methods overlap; other failures include random-order
assumptions and one saved answer dated before its assignment interval. That
interval fixture is now valid, and its exact Undo/relaunch selector passes in
`review-green04`. These results do not establish a full-suite pass.

The standard test target also has inherited unrelated compilation failures.
Focused generation uses the actual app/Core sources and relevant test files;
canonical `make -C apps/ios generate` restores the generated project. The exact
wrapper from shared prerequisite PR #194 supplies explicit focused minimums;
it is not included in this product diff. Full-suite defaults remain 205/4.
Local result bundles and generated specifications are retained under the
ignored `.local/project-ops/recovery` directory.

## Synthetic batch launch verification

The ordinary synthetic-account reset now runs before canonical fixture admission.
The review journey launches that account once, avoiding a metadata-only reset
prelaunch that caused admission to fail. Diagnostic fixture selectors still do
not enter the ordinary account path, and direct container construction cannot
repair or erase existing state.

The final test-helper source through `7f5a0f4` passed the complete safety wrapper
in `native-control01`: six methods, zero failures/skips, including both canonical
account and explicit-reset regression classes. Those checks cover randomized
mixed prompt serving, confirmed review projection/reconstruction, retained draft,
reset isolation across accounts and refusal to repair preserved state. They do
not replace the two-batch UI journey.

## Synthetic recovery screens

![Dark local save failure retains the typed answer](local-save-failed-dark.png)

![Light accepted review awaits reconciliation](lost-response-light.png)

These are disposable fixture states from the manual journeys below.

## Native journeys and manual acceptance

The combined validation source also contains the independently reviewed
related-definition and header slices so shared AppScreen interactions can be
checked. At the combined source `ce10cfc`, `wrap-ui04` passed both light and dark native
UI journeys through the complete safety wrapper: two methods, zero failures or
skips. Each preserves the exact typed draft, prompt and 24-question count through
off/on toggles, finishes ten distinct subjects on both sides, returns to Today,
then finishes the remaining two and returns again in the same process. The dark
case ran in 105 seconds. The runner's ordinary four-minute limit remains intact;
existing controls use a direct existence check before a bounded wait.

The earlier combined dark run reached the second batch but exceeded its test
time allowance. A rejected duplicate CLI timeout override started zero tests;
an interrupted document-integration launch supplies no acceptance evidence.
Those logs remain preserved. `wrap-ui04` uses the normal wrapper and timeout.

Manual checks on combined candidate `05e0b2a` used two disposable namespaces
with denied transport. In light appearance, a radical completion produced the
fixture's accepted-but-response-lost state. Cold relaunch retained the original
uncertain review; Check Status found acceptance, Finish on Device completed the
local save, and Return to Today navigated successfully. The named synthetic store
contains one accepted assignment and one intentionally lost response. That store
summary alone is not a count of POST attempts; focused repository tests cover
absence of replay.

In dark appearance, the one-time local answer-save failure retained `room`, the
same vocabulary meaning prompt, two-question count and Retry Save after cold
relaunch. Retrying produced feedback and a one-question count; Undo restored the
original prompt, two-question count and empty input. Enabling and disabling Wrap
Up before the failure preserved the typed answer. A separate manual dark check
at accessibility XXXL restored incorrect feedback after relaunch; toggling Wrap
Up on/off retained the feedback, count and Undo. It did not complete a full batch
at that text size. The automated light/dark journeys cover both complete batches.

Manual native interaction used Computer Use accessibility actions. Coordinate
clicks and drag gestures were blocked by `-10005: noWindowsAvailable`; no manual
swipe or pull claim follows from those attempts. Synthetic screenshots and the
bounded durable-store summary remain in the ignored recovery evidence area.

Existing on-disk schema migration, spoken VoiceOver and hardware behavior are
not certified by the in-memory storage test. No phone installation or live
account write is part of this delivery. Hosted Actions remain disabled; no
missing hosted check is represented as passed.

## Legacy remaining-boundary upgrade

The counter-only upgrade regression covers remaining limits of one and five,
with zero and two already-started subjects. Before the fix (`c1dce4c` validation
source), all four cases failed: untouched work expanded to ten, while started
work shrank to two. The twelve existing batch neighbors passed.

With product fix `c5d5c15` (`abe0cc0` validation source), all thirteen batch
methods passed through the complete safety wrapper in `legacy-wrap-green01`,
with zero failures/skips and no runtime warnings. Recovery caps/fills membership
using the persisted remaining count without drawing new random values or
changing the saved prompt, draft, or queue. Independent review found no
actionable correctness issue. This does not certify unrelated legacy shapes.

PR review also identified a permanent stale-interval lockout. The explicit
recovery path and verification are described below.

## Explicit recovery from a stale interval

A successful queue refresh can establish that saved work belongs to an earlier
interval. The failed-load screen now offers an explicit confirmation to archive
that work and rebuild the queue. Cancel preserves it. The archive transaction
compares all expected recovery evidence, preserves original session bytes,
pending progress, mutation payload/result bytes and companion timestamps, then
removes only the selected safe work and writes the successor in one save.
Accepted and uncertain journals retain their existing recovery actions.

Saved Work displays the original draft, answer history, completion bits, error
counts and available interval fields. It has no submit/restore action. The active
session preserves compatible input and feedback. New intervals use the normal
priority policy; archived attempts and already accepted history cannot receive
a replacement interval's SRS result. A durable rebuild marker and exhausted
Wrap Up boundary survive interruption.

Verification through product `9c82338` (combined validation `b448ddb`):

- An existing-API baseline regression demonstrated that clearing the active
  session erased a non-active archive row. The active-only clear passes afterward.
- The initial archive candidate passed 27 storage/contract methods; a new
  finalized-feedback batch-count case failed three assertions. After its fix,
  all 29 normal-host storage/contract methods passed the complete safety wrapper.
- The first journey candidate reproduced missing replacement work and old
  history receiving the replacement SRS result: two methods failed four
  assertions. Two subsequent regressions reproduced an exhausted batch failing
  to return to Today and an earlier accepted result being overwritten.
- The corrected candidate passed 92 selected methods through the complete
  wrapper (`quarantine-journey-green04`), with zero failures/skips and no runtime
  warnings. This includes those regressions, existing serving/batch/Undo/interval
  neighbors, held archive/account draining, snapshot compatibility and fixture
  compare-and-swap protection for newer review/account-envelope data.
- Independent persistence and journey reviews found the confirmed edge cases
  above. Their fixes received a final review with no actionable findings.

Manual native interaction used one disposable reviewVocabulary namespace with
denied transport. Correct meaning `room` followed by reading draft `ぱ` created
a half-review. With the app stopped, only that namespace's original saved
interval timestamps were moved seven days earlier; the fixture's current
interval stayed unchanged. This is a synthetic late-cache-refresh setup, not a
server request or live account. The failed load retained the data. Cancel
preserved it; confirming archival returned a fresh meaning question with empty
input and two questions left. The durable archive retains `room`, `ぱ`, the
original half-completion and interval while active pending/mutation rows are empty.

A local UI checkpoint read that recorded archive after cold launch in light
and dark, including accessibility XXXL, scrolled to both saved values, dismissed
the sheet, and verified fresh input/counts again. It passed the complete wrapper
(`manual-archive-20261017-01`, one method, 36 seconds). Its explicitly preseeded
source and manifest stay in ignored evidence; it is not a standalone fixture test
in the general UI suite. Screenshots below were checked for synthetic-only data.

![Saved Work in light appearance](saved-work-light.png)

![Saved Work at accessibility XXXL in dark appearance](saved-work-dark-large.png)

Computer Use could operate the confirmation through accessibility, but toolbar
coordinate clicks still failed with `-10005: noWindowsAvailable`; the reader
checkpoint above supplies its navigation evidence. Large archive collections,
reader error/retry UI, spoken VoiceOver, orientation and hardware remain unverified.

After the archive changes, `wrap-final-ui05` repeated both complete native
batch journeys on combined `b448ddb`: dark 115.875 seconds and light 115.372
seconds, two methods passed through the complete safety wrapper with zero
failures/skips/runtime warnings. The new Saved Work toolbar item was present;
the existing Wrap Up, input, full-subject counts and repeated Today navigation
assertions stayed intact. A subsequent change only corrects singular/plural
confirmation copy; its Swift parse and whole-PR changed-line lint pass.

`quarantine-read-retry05` on combined `cc78ecd` passed all eight stale-work VM
methods through the complete wrapper, including retention of already-read
evidence after a read failure and clearing the error on Retry. It also compiled
the confirmation copy correction. The reader's error/retry UI itself remains
unverified; the view-model recovery path is covered.
