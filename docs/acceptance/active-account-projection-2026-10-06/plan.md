# Active account projection: bounded seed and integration plan

Status: proposed; static inspection only. No source change, build, automated test,
website observation, or Simulator interaction is claimed by this document.

Inspected commit: `c98d425c` (`fix(ios): publish confirmed fixture study resources`).
Date: 2026-10-06. Scope: ordinary `activeMidLevel` fixture composition and its
shared readers. The high-workload manual audit remains a separate slice.

## Confirmed identity gaps

Source paths below are relative to the repository root; line numbers refer to the
inspected commit, not a future implementation.

| Source | Current identity/content | Gap |
| --- | --- | --- |
| `apps/ios/WaniKani/AppFlow/AppContainer.swift:8670`, `dashboardAssignments` | 26 assignments, assignment ID = subject ID, `10...35`, all kanji | None of these subject IDs exists in the ordinary browser catalog. |
| `AppContainer.swift:9054`, `activeAccountReviewEntries` | 12 due assignment/subject pairs `10...21` with copied kanji content | These snapshots exist only in the Review fixture, not Catalog/Progress's subject list. |
| `AppContainer.swift:8698`, future schedule | 14 assignment/subject pairs `22...35` | No corresponding subject snapshots are constructed. |
| `AppContainer.swift:9580`, ordinary Lesson queue | `42 -> 100` Ground radical; `43 -> 101` School kanji; `44 -> 102` School vocabulary | All three assignments are absent from Dashboard/Progress seed; all three subjects are absent from browser catalog. |
| `AppContainer.swift:10025`, raw Summary | Lessons `1...6`; due reviews `10...21`; future reviews `22...29` | Raw lesson IDs do not exist in this account. Runtime Dashboard replaces them with the Lesson repository's `100...102`. Summary does **not** contain `30...35`; those are five-day assignment forecast entries. |
| `AppContainer.swift:8734`, browser catalog | 18 IDs: `301,302,303,304,306,307,308,309,310,311,312,313,314,315,316,317,318,319` | None has an assignment in the ordinary Dashboard seed. Explicit browse states are not proof of account assignment state. |
| `AppContainer.swift:3799`, Progress generation | Assignments `20000...20017` paired with the 18 browser subjects; synthetic stage cycle; review-event assignments `10000...10031` on initial fetch | Separate identities from Today/Reviews/Lessons. Refresh grows generated review history from 32 to 33 without a mutation and advances freshness. |

The Review remap is exact:

| Due ID | Template ID | Display | Template level |
| --- | --- | --- | --- |
| 10 | 302 | 部 / Part | 1 |
| 11 | 303 | 屋 / Roof | 1 |
| 12 | 313 | 都 / Metropolis | 1 |
| 13 | 316 | 写 / Copy | 4 |
| 14 | 317 | 考 / Think | 4 |
| 15 | 318 | 与 / Give | 4 |
| 16 | 319 | 拷 / Torture | 4 |
| 17 | 205 | 二 / Two | 1 |
| 18 | 206 | 上 / Above | 1 |
| 19 | 207 | 下 / Below | 1 |
| 20 | 215 | 義 / Righteousness | 15 |
| 21 | 216 | 務 / Task | 15 |

These aliases already omit component/amalgamation/similar-subject links. Reuse
that exact omission when promoting the alias snapshots into the shared catalog;
copying the source relationship IDs onto an alias would misrepresent its graph.
Original browser subjects may retain their complete 300-series relationships.

Future assignment fields must remain explicit, not inferred from stage:

| Future IDs | SRS stages in ID order | Availability relative to fixture `now` |
| --- | --- | --- |
| 22,23,24 | 3,4,6 | +1 hour |
| 25,26 | 5,6 | +3 hours |
| 27,28,29 | 2,7,8 | +6 hours |
| 30,31,32,33 | 1,4,6,7 | +2 days |
| 34,35 | 3,7 | +4 days |

## Smallest honest canonical seed

1. Declare account `currentLevel = 4`; do not derive it from the maximum catalog
   level. Today currently declares 4, while alias subjects 20/21 retain template
   level 15. Adding them to the catalog must not promote the account to level 15.
   This synthetic above-level content is a known fixture limitation, not evidence
   of official level unlocking. Changing template levels is not part of this plan.
2. Use the existing 26 exact assignments `10...35`, plus three lesson assignments
   `42/100`, `43/101`, `44/102`: 29 distinct assignments. Lesson seeds use stage 0,
   no `startedAt`/review availability, and the explicit fixture unlock date.
3. Include one snapshot for each of those 29 assigned subjects. Reuse the 12 due
   aliases and three existing full Lesson snapshots. Include ordinary Lesson
   relationship targets `201...204` so `100 -> 201`, `101 -> 202,203,102`, and
   `102 -> 204,101` resolve. These four are browse/reference-only; do not invent
   assignments for them. IDs 201 and 204 lack accepted readings and cannot yet
   become kanji Review subjects.
4. Keep the 18 existing browser subjects as explicitly unassigned reference
   content with their supplied browse states. With the 14 future snapshots still
   to be declared, this is 51 unique subjects: 29 assigned + 22 reference-only.
   Do not generate 18 extra assignments just to preserve prior generated distributions.
5. Future `22...35` content is a real prerequisite, not a silently filled gap.
   The inspected templates do not provide fourteen unused, distinct, complete
   kanji snapshots. Available unused examples include 304, 217, and 218; 201/204
   lack readings and 101 is already a Lesson subject. Do not cycle the twelve due
   templates, fabricate fourteen official subjects, or insert empty kanji merely
   to satisfy identity validation. The smallest explicit synthetic alternative is
   fourteen numeric meaning-only radicals, labeled as local fixture content,
   paired with a deliberate future-assignment type change to radical while
   preserving IDs/stages/times. Root must decide and document that fixture change
   before enabling the canonical seed. Keeping future assignments as kanji instead
   requires fourteen declared complete subjects; this plan does not claim them.
6. Seed historical ReviewData using existing reviewed assignment/subject pairs,
   explicit timestamps and exact event keys. If retaining the 18-today/14-previous
   demonstration, construct those 32 events directly from the declared 26 pairs;
   do not increment history on a read. Full-sync date remains `now - 300 seconds`
   until an actual fixture full-sync event is modeled.
7. Initial SRS counts from the existing 26 assignment seeds are Apprentice 10,
   Guru 12, Master 3, Enlightened 1, Burned 0. Three lesson stage-0 assignments do
   not belong in those active SRS buckets. The old hardcoded 3/9/2/2/1 counts and
   1/3 radical, 3/4 kanji progress are not acceptance targets. Derive counts and
   level progress from the declared seed and disclose resulting UI changes.

No authentication or subscription metadata is inferred from this projection.
`RootAppRuntime.swift:291` constructs fixture authentication/scope;
`App/Fixtures/UITestAPITokenValidator.swift` validates to `Void`, not a user/level
record. Settings entitlement selectors remain separately owned. Cached manifest
display/inspection currently infer level from browser content at
`AppContainer.swift:2130,2153`; ordinary canonical composition should use the
explicit profile level there too. Never read a real account to fill these fields.

## Readers and mutation publication

Existing high-workload adapters can be reused, not replaced:

- Dashboard repository (`1540...1623`) already overlays Lesson availability and
  accepted Review IDs, and reads projected assignments/progress when supplied.
- Progress factory (`2285`) supplies `accountProjection`; repository (`3893`)
  uses projected subjects, assignments, events, level, and freshness. Remove the
  read-count-generated history from the ordinary canonical path, not from narrow
  legacy profiles.
- Catalog/Search/Detail factories (`2601`, `2626`, `2658`) share
  `UITestSubjectBrowserRepository.projectedSubjects` (`4418`). Promoting the due
  and Lesson snapshots into this list makes their identities navigable.
- Review repository factory (`2932`) and Lesson factory (`2960`) already receive
  the same projection store. Review finalization (`6587`) publishes confirmed
  resources with journal state. The current declared response has unknown next
  availability (`nil`); do not invent an SRS interval.
- Lesson accepted publication must use the returned same-ID assignment with
  stage 1 and declared availability. Response loss without confirmed acceptance
  must not change the shared projection. Confirmed reconciliation and replay must
  apply at most once.
- Subject-navigation candidates currently read `browserSubjects` (`2170`);
  construct that immutable canonical union before factories are made. Relation
  reads must resolve within that same declared union.
- Extra Study has independent generated inputs; this bounded extension does not
  claim to unify it. Track that separately rather than calling the whole platform
  coherent after Today/Progress/Catalog pass.

## Ordinary versus dedicated selectors

Introduce one explicit ordinary-active predicate at composition, reuse it for all
canonical inputs, and keep it narrower than `scenario == .activeMidLevel` alone.
First enable only `fixtureScenario == .activeMidLevel` with no explicit
`-UITestScenario`, no fixture script, no Review lifecycle script, and no dedicated
content/profile selector. Do not expand offline/submission-fails-once this slice;
their shared active queues remain existing behavior pending separate adoption.

Preserve `-FixtureReviewSingleRadical` and every typed script's original identities.
Keep dedicated Progress long-history/overflow/mixed-empty/correct-percentage and
Dashboard comparison profiles separate. Keep relationship/dense/authoritative-
empty/unavailable, high-volume search, alternate-reading, Lesson content replay,
queue drift, and source-content probes separate until their declared seed can
pass canonical coverage without removing the condition they test. Ordinary
Light/Dark/Dynamic Type changes are presentation, not reasons to opt out.

Failure-only selectors that do not change identity (for example a confirmed
submission failure or retry boundary) may later reuse the canonical seed, but
must be admitted intentionally with focused compatibility evidence. Never
silently fall back after a malformed explicit selector; strict selector validation
and production deny-all admission stay unchanged.

Compatibility at risk: old tests/screenshots relying on static SRS distributions,
18-result search/catalog totals, alias detail absence, synthetic Progress refresh
increments, cached `max(level)`, or Lesson count 6 in the raw Summary. Preserve
legitimate dedicated-probe expectations; update ordinary-account expectations
only to observable canonical data. Use a fresh namespaced account for initial
manual evidence; do not erase old namespaces or migrate their identities silently.

## Two observable contracts before implementation

1. **One readable account before and after a confirmed Review.** Through actual
   root factories, prove all 26 assignment/subject pairs are resolvable in Catalog
   detail and typed correctly; due Reviews is exactly `10...21`, future timing is
   unchanged, and Today/Progress agree on explicit level and SRS counts. Accept
   one due item through the fixture repository; require its returned stage and
   exact accepted event in both projections, due count 12 -> 11, unchanged other
   cohorts/full-sync date, stable history on refresh, and the same result after
   same-namespace reconstruction. Check retry/replay does not duplicate the event.
2. **One readable Lesson transition, not an optimistic count decrement.** Initial
   Today availability, picker and full Lesson queue agree on `42/100,43/101,44/102`;
   all three detail routes resolve with `.inLessons`. Confirm assignment 42 starts:
   require only subject100 to become `.inReviews`, returned stage1 to appear in
   Today/Progress, available Lessons 3 -> 2, and unchanged Review events/future
   cohorts/full-sync date. A response-loss-unconfirmed attempt must retain the
   before-state until explicit local reconciliation; replay/relaunch must retain
   exactly one accepted transition and the remaining two lessons.

Root should record the expected-red failure before adding composition wiring.
These contracts support, but cannot replace, manual committed-build navigation
between Today, Lessons/Reviews, Progress, Search and Detail; light/dark/larger text
checks; and the website comparison required by each affected inventory item.

## Technical Analysis

Problem: ordinary active-account screens still compose unrelated identity sets,
static progress, and read-generated history; the checked projection cannot accept
that seed without missing-subject errors.

Proposed solution: declare one minimal typed seed, resolve the fourteen future
subjects explicitly, and reuse the already-wired confirmed-publication store and
readers. Root owns source, project generation, tests, persistence and integration.
This plan is not a parity verdict or permission to broaden the current manual slice.

## 2026-10-06 decision addendum: declared future subject content

Root approved the synthetic-radical option for ordinary active-account future IDs
`22...35`. `HermeticActiveAccountFutureSubjectCatalog` now supplies fourteen
distinct level-4 numeric radicals with accepted meanings `Future Fixture 22`
through `Future Fixture 35`. Each mnemonic identifies local fixture purpose.
There are no readings, relationships, audio, or official subject URLs.

This helper constructs subjects only. Root's later integration must deliberately
change these fourteen assignments from kanji to radical, retaining their exact
assignment/subject IDs, stages, and availability timestamps from the table above.
The content is for future-queue presentation and account-projection checks, not
official subject-content or SRS-interval verification. Account level remains an
explicit 4; the existing level-15 due aliases remain a documented synthetic
limitation and do not establish authentication metadata or level-unlock behavior.

Two focused model tests check complete identity coverage, distinct typed accepted
meanings, absent external/study-content dependencies, and bounded lookup. They
have not been executed. Root factories, assignments, project configuration and
parity verdicts are unchanged. Expected-red contracts, integration and manual
verification follow only after the current high-workload manual gate.
