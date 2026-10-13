# Common named-account comparison

## Source and evidence

The app source is `65e6cc81f6de51ae8da55c713a79458c8f5431c7`.
The committed StrictFixtureAudit app built successfully with zero reported errors,
warnings or analyzer warnings. The [build receipt](native-compile/README.md) is
app-only evidence, not test execution.

The [manual log](simulator/manual-log.md) records 56 captures and actual taps,
input, scrolling, refresh, sheet dismissal and cold relaunch on the owned iPhone
17 Simulator. Fresh namespaces keep ordinary active, empty-queue and high-workload
personas separate. All five actual-process fixture guards passed before input on
each initial and cold process. No reset or script selector was supplied.

The [capture metadata](capture-metadata.json) retains original hashes, filesystem
capture times, source commit, persona, device, appearance and one result per image.
There are 32 Light/Default, 8 Dark/Default, 8 Dark/Accessibility Medium and 8
Light/Accessibility Medium captures. Those counts do not mean every route has
all four gates. Several distinct card families do; other checks use Light/Default.

The [website observations](website/observation.md) come from actual rendered
Helium Incognito public pages. Part was observed before and after the native
walkthrough, with captures at 14:09:58 and 15:15:57 UTC. Item Spread's public Table
View illustration was observed and captured at 15:16:58 UTC on October 13, 2026.
These are read-only references. No authenticated owner page or live mutation was
used, and no exact account-state equivalence is claimed.

## Sequential comparison

| Inventory scope | Website reference and native observation | Matched behavior or documented difference | Verdict for the whole inventory item |
| --- | --- | --- | --- |
| SUBJECT-005/034/037 | Public Part identifies a Level 9 kanji with component, meaning, reading and related-subject groups. Native active/empty Part 302 is a Level 1 reference, Locked and unassigned. Workload 1000 is explicitly a synthetic radical. | Shared assignment state is internally coherent. No unsupported accuracy, streak or account origin is invented. Public Part cannot expose the missing assignment/history state. Fixture content and level are not exact website content parity. | Partial. Reader coherence is verified within this slice; full subject content and same-account comparison are not. |
| PROGRESS-005 | Official Item Spread Table View has Apprentice, Guru, Master, Enlightened and Burned rows, type breakdowns and totals. Native active/empty spread is 10/12/3/1/0; workload is 240/0/0/0/0. | Groups, ordering and type/count information match the documented semantics. The native default table uses R/K/V/All headings without the website's colored pills or stage icons. Larger text switches to stacked cards with full type labels. This preserves count information and avoids crowded columns. Graph and compact row disclosure are not exercised by this packet. | Partial. Four-mode workload table/card evidence does not verify the full spread feature. |
| PROGRESS-007/016/036 | Active/empty retained activity is 18/14 at 91%/95%; workload is 18/14 at 86%/93%. All show 2 recorded days and account origin unavailable. | Refresh and reconstruction retain event-backed history independently of empty queues and unavailable lifetime statistics. The native labels describe incomplete retained coverage, not complete website lifetime history. No fresh rendered Reviews Completed, Correct Percentage or Days Studied website comparison was performed in this packet. | Partial. Local reader/history correctness is verified; full website period/lifetime equivalence is not. |
| PROGRESS-006 | Native Critical Items says no retained review statistics are available. No same-state official account page was available. | The prior false healthy-account inference is absent in all three common personas. Existing separate Critical-copy evidence contains public guide observation and four-mode copy checks. This packet adds common-persona integration, not a live unavailable-statistics comparison. | Partial, with exact official transient/account state blocked-verification. |
| TODAY-001/003/016 | Active has 3/12; empty has 0/0 and a future forecast; workload has 15 recommended Lessons, 80 in Advanced and 200 Reviews. | Refresh and cold reconstruction preserve counts. Recommendation is not confused with the full queue. Empty and workload Today count cards are readable in all four inspected combinations. No fresh live Dashboard comparison occurred here. | Partial. Full Today behavior, hierarchy and states require their own complete audit. |
| REVIEW-019 / LESSON-024 | Empty persona reaches real native empty destinations from Today. | Empty copy, disabled/no-session behavior and Return To Today work in all four inspected combinations. No live empty queue was changed to obtain a website state. No answer or study submission occurs. | Partial for full route requirements; these empty fixture states are manually verified. |
| SUBJECT-007/011/042 | Active Search accepts Part, shows three local results, retains query/results on Back. Empty namespace begins blank. Workload cold-launch restores subject 1000. | Input and selection work locally. No onscreen software-keyboard layout, spoken focus order, exact website Search behavior or full authentication cross-account clearing is proved. Cold subject identity restores, but its scroll position does not. | Partial. The initial active offscreen AX Subjects action remains unexplained and is not counted as correct first-entry navigation. |
| EXTRA-001/002/003 | Active/empty availability is assignment/event-backed; active cold Today exposes 10 Recent Lessons, 3 Recent Mistakes and disabled 0 Burned Items. Workload AX exposes 240/3/0. | The active disabled Burned tap does nothing. This packet does not begin or complete a practice flow and does not promote list/count evidence to genuine study acceptance. | Partial. |

## Accessibility and safety limits

AX labels and values were inspected, including unique result IDs, disabled controls,
complete stage summaries and progression text. Larger-text cards and wrapped dates
were visually inspected. This is not spoken VoiceOver, measured contrast or precise
touch-target evidence. Simulator spoken VoiceOver remains an unverified gate.
Portrait is the inspected contract; no orientation pass is added.

Mutations and reconstruction in automated contracts use isolated fixture actors
and stores. The manual walkthrough starts no lesson, Review or Extra Study session
and edits no material or setting. It only changes the owned Simulator's appearance
and text size as requested. No owner device, preview, credential or account mutation
was accessed during this continuation.

## Automated evidence, separate from manual evidence

The actual [RED](red-01/) ran two parameterized methods across six cases and failed.
The actual [GREEN](green-01/) passed ten methods across fourteen expanded executions,
with zero failed, skipped or expected failures. Fourteen is not a full-suite count.
The same six new cases pass unchanged after the shared reader repair. Focused
neighbors cover held Subject readers, strict root factory isolation, confirmed
active Lesson/Review restoration, workload Lesson publication/restoration and the
frozen mixed Review preview. Original compiler warnings remain in the test receipt.

Whole inventory verdicts remain partial or blocked-verification where stated.
There are no user-approved exclusions in this packet.

The [independent visual review](independent-visual-review.md) inspected all 59
originals and confirmed their hashes, byte counts and native dimensions. It found
no new actionable visible defect or credential disclosure, while retaining the
unexplained initial offscreen AX action and top-only detail restoration.
This review does not close unobserved interaction, live-account or accessibility gates.

## Technical Analysis

- Problem: ordinary named accounts previously mixed real fixture assignments and
  retained events with diagnostic availability, lifetime accuracy and account origin.
- Solution: checked explicit-only profile admission and shared reader projection,
  with fresh Locked reference normalization and no invented lifetime statistics.
  Focused native tests and the committed-app manual walkthrough verify this bounded
  repair without treating it as complete parity.
