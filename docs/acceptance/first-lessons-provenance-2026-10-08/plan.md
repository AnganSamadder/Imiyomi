# First-lessons provenance and additive account plan

October 8, 2026. Plan only. The public Level 1 roster now has a fresh rendered
record, but no inspected local record establishes its official numeric identities,
complete study material or initial lesson ordering. No roster, progress or history
was added. No product/tests, UI, browser, network, build, test job, credential,
account or persistence operation occurred in this slice. No acceptance is claimed.

Primary requirement is `LESSON-001`, Lesson availability and queue. Supporting
requirements are `LESSON-002/003/004/007/009/014/015/025/026/034/035` only to the
extent their specific behaviors are eventually exercised. No whole-ID verdict
or inventory change follows from this plan.

## Pinned scope

New isolated worktree `.worktrees/first-lessons-provenance-20261008`, branch
`docs/first-lessons-provenance-20261008`, starts at
`e85a72315cc03aeea766a97af385fb509a232f4b`. It was absent before creation.
Only this new plan is owned. Root owns selectors, AppContainer, runtime, shared
graph/persistence, project registration and all execution lanes. No DerivedData,
Simulator or browser lane is assigned.

Preserve the ordinary no-work `newUser` repair
`9393e03c6d7671e579cf87f3b4214c634dc4eecc`, its seed revision 1, declared level 1,
empty catalog/assignments/history and nil full-sync time. Its test file is
unchanged at both that commit and this base, blob
`167ed383b307520c93659405fd535909a008284f`:

```text
WaniKaniTests/FixtureNewUserAccountCoherenceTests/test_newUser_noWorkFixture_readersShareAccountThroughRefreshAndRestoration
WaniKaniTests/FixtureNewUserAccountCoherenceTests/test_newUser_legacyNamespace_refusesAdmissionWithoutRewritingData
```

These are existing selectors, not executed by this worker. Do not replace their
zero assertions with 25, reuse their namespaces, change the meaning of `newUser`,
or silently upgrade existing empty accounts into first lessons.

## Official rendered records inspected locally

| Record | Provenance and inspected facts | Limits |
| --- | --- | --- |
| Fresh Level 1 public page | `3615e617`, `docs/acceptance/new-user-baseline-2026-10-08/official-observation-attempts.md`, blob `bef79105a4d8e2db2b25487b0502de81cfcc7198`; later observation at approximately 02:28 UTC, October 8, through Helium Computer Use | Earlier 02:05-02:14 blanks remain accurate. Later record has all 25 radical names/slug links and display order. No detail opened, no initial lesson queue, numeric IDs, lesson positions or mnemonic/image references. Screenshot inspected inline by QA; no durable browser PNG claimed. |
| Recent first-lessons guide | `docs/acceptance/fixture-new-user-account-coherence-2026-10-07/plan.md`, around 06:20 UTC, October 7 | Rendered Name/Examples/Quiz, Start Lessons, Advanced, Select All and initial set of 25 radicals. Public instructions, not an authenticated initial-account queue. |
| Drop quiz illustration | `docs/acceptance/workload-persona-manual-2026-10-06/README.md`, W3, around 17:10 UTC, October 6 | Blue Drop identity, Radical Name, typed `drop`, submit/feedback structure. An illustrative subject is not proof that Drop is the first lesson. No official ID or mnemonic payload. |
| Historical first-lessons guide | Local history `113141e4e9e2e82330b71506a5d9d552ab5e53c7`, `apps/ios/designs/reference/parity/workstreams/lessons/helium-first-lessons-guidance-2026-08-20.md`, blob `e0c4e115167954d4471783e3fe47f20c8c158d70` | Read-only August 20 text supports Name/Examples, meaning-only radicals and mnemonic image when available. Screenshot unavailable. Not fresh ordering/content proof. |
| Historical Radical Examples | Same history commit, `apps/ios/designs/reference/parity/workstreams/lessons/helium-wave10/lesson-035-038-rendered-relationship-observation-2026-08-21.md`, blob `325b0458152cc5e6abfef0a5e3a01250a29fcffd` | Guide's Ground lesson shows One, Three, Above in that order. Public Ground detail starts Above, Below, One, Three and a larger grid. Lesson subset/order cannot be replaced by detail-page order. No numeric relationship IDs established by the text. |
| Historical assignment-start API observation | Same history commit, `apps/ios/designs/reference/parity/workstreams/lessons/wave15/helium-observation-2026-08-21.md`, blob `7585dae506dc5ccbf06379b3ec6a148a68e80ec7` | Rendered `PUT /v2/assignments/{id}/start`, nonnil unlocked prerequisite, returned stage 1, started date and available date. No exact interval, repeated-start idempotency or response-loss contract. No request performed. |

The three historical paths are absent from the tracked base and were read with
`git show`; no file or screenshot was restored. The relationship record references
22 screenshots, which were not opened or recertified here. All website facts above
are retained observer records, not fresh observations performed by this worker.
The October 8 guide attempt stayed blank in its observed window; the Level 1 page
later rendering does not prove that the guide subsequently rendered.

## Exact fresh roster provenance

The table reproduces the Level 1 **display order**, not a lesson queue. Its public
source is `https://www.wanikani.com/level/1`. Each path below is recorded by the
later observation as matching the lowercase English name. Displayed name is known;
API meaning arrays, auxiliary/accepted-answer flags, exact glyph values, mnemonic
text, character-image URLs/metadata and mnemonic-image references are unavailable
for every row in this observation. `U` means not established, never zero or absent.

| Display index | Rendered radical name | Official detail path | Official numeric subject ID | Official lessonPosition |
| --- | --- | --- | --- | --- |
| 1 | Barb | `/radicals/barb` | U | U |
| 2 | Big | `/radicals/big` | U | U |
| 3 | Construction | `/radicals/construction` | U | U |
| 4 | Cross | `/radicals/cross` | U | U |
| 5 | Drop | `/radicals/drop` | U | U |
| 6 | Enter | `/radicals/enter` | U | U |
| 7 | Fins | `/radicals/fins` | U | U |
| 8 | Ground | `/radicals/ground` | U | U |
| 9 | Gun | `/radicals/gun` | U | U |
| 10 | Lid | `/radicals/lid` | U | U |
| 11 | Mountain | `/radicals/mountain` | U | U |
| 12 | Mouth | `/radicals/mouth` | U | U |
| 13 | Nine | `/radicals/nine` | U | U |
| 14 | Person | `/radicals/person` | U | U |
| 15 | Power | `/radicals/power` | U | U |
| 16 | Prison | `/radicals/prison` | U | U |
| 17 | River | `/radicals/river` | U | U |
| 18 | Seven | `/radicals/seven` | U | U |
| 19 | Slide | `/radicals/slide` | U | U |
| 20 | Stick | `/radicals/stick` | U | U |
| 21 | Sun | `/radicals/sun` | U | U |
| 22 | Toe | `/radicals/toe` | U | U |
| 23 | Tree | `/radicals/tree` | U | U |
| 24 | Two | `/radicals/two` | U | U |
| 25 | Woman | `/radicals/woman` | U | U |

This roster does not establish which assignments a real newly registered account
unlocks, their account-specific assignment IDs, their order, daily recommendation,
default batch selection or related example payload. Do not infer numeric IDs from
alphabetical index, URL slug, API-looking sample URLs or recollection.

## Local content is not official identity provenance

Current tracked source and the selected historical fixture/catalog revision were
searched for named roster seeds. No source-backed official 25-item numeric mapping
was found in that bounded search. The tracked legacy `WaniKani` checkout was also
checked for catalog/seed filenames; it supplied no additional mapping. This is
not a claim to have audited every local branch, machine file or Git blob. No
credential files, runtime defaults, live database or account exports were read.

| Local source at the pinned base | Exact declared local data | Why it cannot supply the missing official mapping |
| --- | --- | --- |
| `apps/ios/WaniKani/App/LessonFixtures.swift:25-31` | Subject 101, Radical One, glyph `一`, slug `one`, level 1, assignment 201; no lessonPosition, mnemonic or image | File explicitly says synthetic account data. One is not a name in the fresh 25-radical roster. This diagnostic is not the ordinary shared persona. |
| `AppContainer.swift:10062-10104` | Ground Radical subject 100 / assignment 42, glyph `一`, level 1, accepted local Ground meaning and authored line-on-ground mnemonic; no lessonPosition or image | Name matches the public roster, but numeric identity, answer flags and mnemonic are fixture declarations. The same seed includes School kanji 101 / assignment 43 and School vocabulary 102 / assignment 44. It is a three-item active diagnostic, not first lessons. |
| `AppContainer.swift:10249-10257,10401-10409` | Related Tree Radical 202, glyph `木`, and Lid Radical 220, glyph `亠`, level 1; meanings Tree/Lid, no lessonPosition, mnemonic or image | Relationship-only local content is not evidence of an unlocked initial assignment or official ID. Matching a public name is insufficient. |
| `HermeticFixtureLessonInitialSessionScript.swift:144-207` | Local assignments 71101/71102/71103; subjects 81101 Radical Line, 81102 Kanji Mountain, 81103 Vocabulary Mountain; local positions 1/2/3 and authored mnemonics | Transport-free durability script. Mountain here is a Kanji, not the roster's Radical Mountain. Positions describe this three-item test selection. |
| `HermeticHighWorkloadSubjectCatalog.swift` | Lesson identities 8000-8079, numeric radical glyphs, `Fixture N` meanings and synthetic-only mnemonic | Explicitly not official subjects. The 80-item stress queue cannot prove authentic first-account availability or content. |
| `WaniKaniTests/ModelsTests/SubjectTests.swift:14-58` | Authored decoder JSON pairs ID 1 / level 1 / Beggar slug and image URL with a ground mnemonic and position 0 | No captured API provenance; values are decoding inputs. Beggar is not in the fresh Level 1 roster. An API-shaped URL does not make this an authoritative payload. |
| `WaniKaniTests/ModelsTests/SubjectDecodingTests.swift:81-110` | ID 42, synthetic slug/content, position 1, example.invalid image/audio; test dictionary reused for subject types | Explicit synthetic wire-shape coverage only. |

Current ordinary `newUser` admits a checked empty account at
`AppContainer.swift:8487-8498`. Its legacy `.newFreeUser` supplies no lesson queue
because `lessonQueue()` requires `.activeMidLevel` outside a separate reading
hierarchy diagnostic. Existing standalone `lessonsReady`, workload and durability
scripts must keep their meanings and identity partitions.

## Ordering and material boundaries

`WaniKaniCore/Models/Subject.swift` exposes decoded Radical `lesson_position`,
meaning/mnemonic, character-image and amalgamation fields. `SubjectSnapshot`
preserves an optional lessonPosition and optional mnemonic. Their model shape
does not prove the values for the roster.

`LessonSessionRepository.swift:254-289` currently sorts by level, subject-type
priority, nonnil lessonPosition, localized case-insensitive slug, subject ID,
then assignment ID. With all positions nil, alphabetical-looking fallback can
produce a plausible queue that is still unverified. The fixture repository may
instead receive an explicitly ordered array; neither establishes official order.
`LessonSessionViewModel.swift:1461-1463` retains fetched queue ordering and calls
picker grouping presentation-only. Preserve that separation.

The fresh page's sorted roster, guide's illustrative Drop, Ground's example
ordering and API `lesson_position` are four different facts. Do not combine them
into an invented initial lesson order. Likewise, Ground's general detail grid
does not supply lesson Examples IDs/subset/order. Character images render radical
identity; a mnemonic illustration is separate content. A local Beggar image or
silent audio asset proves neither of those assets for the 25 first radicals.

## Smallest additive candidate and decision gate

Propose a distinct `newUserFirstLessons` fixture account, not an alias or changed
default for `newUser`. The exact selector is **not implemented or supported**
yet. Root must first choose a provenance mode:

1. For official-content comparison, obtain a non-sensitive, versioned public
   content record with source/retrieval provenance for every numeric subject ID,
   type/level, lessonPosition, meaning/accepted answers, mnemonic and declared
   image reference, plus explicit evidence of actual initial queue ordering.
   Inspect it before building the seed. Account-specific assignment IDs must
   remain local fixture identities. No credential use or live lesson start is
   authorized here; a future source-fetch lane requires root's grant.
2. If root explicitly approves an earlier transport-free behavior candidate,
   use newly declared **fixture-local** subject and assignment IDs in its own
   namespace, with no claim that the IDs identify official API resources.
   Document each local identity's observed display-name/slug association and
   every authored field separately. Choose an explicitly labeled deterministic
   local order, not an asserted official order. Do not silently add guessed
   glyphs, mnemonic stories, examples, images or API answer flags. Such a
   candidate can exercise queue/count/session behavior but cannot close official
   content, mnemonic/image, initial ordering or first-account parity gates.

No concrete numeric IDs, mnemonic content or synthetic response dates are chosen
by this plan. A separate fixture manifest can carry provenance without changing
production Subject schemas. Do not overload `lessonPosition` with the display
index under an official-source label. Prefer a minimal unique local ID mapping
over reusing ambiguous 100/101/102 or decoder IDs. Root must check collisions
within the admitted graph, not claim a globally reserved official numeric range.

After that decision, the smallest initial-only account declaration is level 1,
25 explicitly selected radical subjects and identity-matched local assignments,
stage 0, unstarted, visible, unlocked at a declared fixed study time, with no
passed/burned/review activity or fabricated freshness. Exact availability dates
and full-sync time need explicit fixture declarations; nil is not evidence of
official absence. No invented Kanji/Vocabulary progression or account-level
target totals. If examples need related subjects, include only a sourced or
explicitly local locked relation cohort. Do not turn examples into new unlocked
lessons or borrow an entire active-account history.

Root admits this seed/profile/revision before any namespace metadata writes,
uses one checked graph for Today, Summary, Lesson queue/picker/study, catalog,
Detail, Progress and Extra, and restores matching accounts unchanged. Legacy,
mismatched or corrupt state fails before writes. A fresh namespace is required;
the existing no-work namespaces remain preserved. Batch size, today's allowance
and all 25 available items are separate declared quantities. Guide illustration
Today15/Reviews87 is not a new account's account data.

Initial presence and interrupted **unaccepted** study are the first bounded
journey. A later accepted Lesson may publish only the confirmed returned
assignment, not a fabricated Review. Returned stage 1/start/availability come
from an explicit response contract. The historical API text gives no exact
review interval, so a four-hour schedule cannot be inferred. Successful local
start must update shared readers without refreshing full-sync time. Acceptance,
lost-response recovery and Review scheduling remain separate until exercised.

## Proposed acceptance and ownership, all pending

Safety facts are that `newUser` remains no-work and first-lessons construction
cannot read production/account data or reinterpret restored namespaces. The
strongest cheap future proof is an actual-root contract using independent literal
manifest facts, followed by the current two no-work selectors as neighbors.
No authored test, source inspection or roster count is a runtime pass.

- Root owns the additive selector in Core/root mirrored enums and strict
  resolution, AppContainer/profile admission, shared assignment/catalog graph,
  Today/Summary/Progress/Extra readers and project registration. Unknown/repeated
  selectors must still fail before dependency construction. Diagnostics retain
  their existing routing.
- A seed worker may own one small checked Core manifest/builder and focused
  Swift Testing contracts after source mode is chosen. Initial-only construction
  must reject duplicate/missing IDs and wrong subject types; it must expose no
  restored-account transform or implicit max-level rule.
- A test worker may own one new actual-root Swift Testing contract. Require the
  chosen explicit 25 identities, correct types/level/stage, shared queue and
  declared picker order, independent recommendation/batch counts, zero due
  Reviews and initial review history, nil-or-declared freshness, fixed profile,
  and unaffected locked relations. Cover read refresh and same-namespace
  reconstruction. Trap production construction and require zero external
  requests/account mutations while allowing expected local session records.
- A second bounded journey may select a small explicit subset in the actual
  Advanced picker, create a durable unaccepted study session, navigate previous/
  next, enter Quiz without accepting, then reconstruct with exact selected
  identity/order/position/draft retained. Use existing session APIs, not private
  defaults decoding or a test-only account inspection API. Publication failures
  and accepted lesson completion require their own meaningful later check.
- Root runs registered RED before implementation and GREEN plus the unchanged
  no-work/admission/session neighbors after integration when a lane is granted.
  No build or test is run in this document slice.
- QA separately observes a committed native Today availability, full picker,
  sampled first radical Name/Examples/mnemonic/image where sourced, navigation,
  study-to-quiz and unfinished relaunch. Sample Light/Default, Dark/Default,
  Accessibility Medium and spoken VoiceOver. Recompare safe public rendered
  references after implementation; never activate the owner's live Start Lessons.

`LESSON-001` supports initial availability; `002/034` picker/batch;
`003` ordering; `004/007/009` Radical meaning/mnemonic content;
`014/015` navigation/study-to-quiz; `025/026` interrupted/relaunch state;
`035` lesson-specific Examples. A synthetic-only candidate cannot promote
unobserved official content/order, and no one journey verifies whole IDs.

## Remaining unavailable facts and handoff

Blocking official-content facts are all 25 numeric IDs/lesson positions, complete
meaning and mnemonic payloads, exact glyph/image references, lesson-specific
example identities and ordering, and authentic initial account eligibility/order.
The current record establishes displayed names/links/count and guide hierarchy
only. Official live initial-session, acceptance, cooldown and error states remain
mutation-limited, not approved exclusions. Fresh final comparison and native
manual/appearance/VoiceOver gates are also pending.

Root can now choose whether to obtain safe content provenance first or explicitly
authorize a clearly labeled fixture-local behavioral candidate. No implementation
or source mode was assumed here. No official subject sequence should be generated
from this table, and no stored account should be edited to create that proof.

## Checks and Technical Analysis

Local tracked source, selected historical text and source blobs were inspected.
Named-file scope and full staged plan were reviewed; `git diff --cached --check`
passed. Only this plan changed; protected tests/product/seed revisions and every
namespace remain untouched. Runtime and manual checks were not performed.

Problem: the fresh public roster does not supply API identities, lesson order or
complete study content, while existing local numeric seeds are diagnostic and
sometimes reuse numbers for unrelated types. Replacing the accepted empty persona
would erase its verified meaning and invent first-account evidence.

Solution proposed: preserve no-work `newUser`, require an explicit provenance
decision, then admit a separate initial-only first-lessons graph with independently
declared identity/order and bounded reader/session contracts. This commit changes
only the plan; all implementation and acceptance remain pending.
