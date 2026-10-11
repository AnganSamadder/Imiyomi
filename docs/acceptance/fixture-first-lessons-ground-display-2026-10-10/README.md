# Ground fixture display supplement

October 10, 2026. Prepared from protected-main `1858b0cb`.
Scope: `LESSON-004/007/009/035`, with no whole-ID acceptance.

## Tests first; execution boundary

The Swift Testing contracts were written before implementation. RED is **not
run**: the existing SwiftPM target includes unrelated app-root fixtures; no small
existing runnable CLI target was found. A missing-type compile error would not be
behavioral RED and was not attempted. Root owns strict-target registration and
execution. No Xcode, Simulator, UI, network or broad harness setup is authorized.

## Content and safety contract

The only public visual source is the saved publisher illustration at commit
`8c9289ce`, `docs/acceptance/lesson-return-header-go-integration-2026-10-10/website/LESSON-004-official-ground-examples.png`,
SHA-256 `81867af263e2e211dcf8f622d044e58a186203a3c7d64ef4cceacc7458f67d1a`.
It shows Ground's glyph 一, Name/Examples hierarchy and 一/One, 三/Three,
上/Above example cards. It is not an authenticated lesson or API roster.

Keep the revision-1 seed and its existing nil-content tests unchanged. A pure
function supplements only the canonical `930008` radical/ground, level-1,
Ground-name/answer-policy snapshot while it is in Lessons. It accepts the exact
empty baseline or its exact previous display overlay; incompatible identity or
preexisting content is refused, not overwritten. The immutable result is a
Lesson display copy plus ordered example subjects, never an account projection,
assignment or queue. No storage, admission, network or production dependency.

Example IDs `950001..950003`, slugs, display level 1 and relationship order are
explicit synthetic metadata, not official API data. Their primary meanings are
display labels with `acceptedAnswer: false`, not declared quiz answers. Examples
are locked display-only subjects with no assignments. Readings, mnemonics,
images/audio, API identities, URLs and unobserved metadata remain unprovided.
No mnemonic is added. Result metadata carries this synthetic-content notice;
root must retain it when documenting/presenting the fixture.

## Root-only integration and acceptance

Root acceptance criteria, written before runtime wiring:

- Actual admitted ordinary first-Lessons root exposes Ground glyph and ordered
  One/Three/Above examples in the Lesson repository and picked study session.
- Account revision1,25 subjects/25 assignments,15/25/0, nil seed content, browser
  catalog, Summary and confirmed account-envelope bytes remain unchanged.
- Same-namespace reconstruction restores the selected Ground session using
  assignment IDs only; no example identity enters persisted study/account state.
- Refusal and accepted-start allowance neighbors still pass; deny-all remains
  resolved and no production factory, external request or mutation is invoked
  by display/relationship reads.
- The native screen visibly reaches Name/Examples via ordinary controls/scroll,
  labels synthetic metadata, and fits Light/Dark at Default/Accessibility Medium.
  Manual comparison and representative accessibility observations remain required.

Fresh pre-wiring Computer Use observation, public incognito Helium at
UTC23:07–23:08, official First Lessons guide: Ground blue glyph/name header,
Name/Examples tab priority, pink 一/One, 三/Three and 上/Above example cards;
Name illustration also shows mnemonic story/image and Name Notes. The latter
remain known unprovided content here, not an exclusion or evidence of absence.
No live lesson/note action. Existing saved publisher illustration above is the
durable source; fresh full-page observation remained inline Computer Use output.

1. In the existing `usesCanonicalFirstLessonsAccount` branch, keep seed creation,
   `admitInitialAccount`, seed revision, account projection, browser subjects,
   assignments and Summary unchanged. While mapping admitted available
   assignments to `LessonQueueItemSnapshot`, supplement only subject `930008`.
   Propagate refusal; do not force-unwrap, silently fallback or rewrite stored data.
2. Make the existing resolved Lesson-related-subject list mutable locally and
   append the returned three example subjects only when Ground is supplemented.
   Pass it through the existing container/repository seam. These subjects must
   never enter admitted account subjects, catalog, assignments, Summary or queue.
3. Register the new pure test in the strict Integration target and selected list.
   Add actual-root checks for enriched Ground/examples and unchanged account
   envelope bytes, 25 assignments, 15/25/0, deny-all/no mutations, occupied
   namespace refusal, same-namespace restoration and one accepted allowance start.
   Existing seed/account/coherence assertions must remain unchanged.
4. Fresh manual checks must visibly reach Ground Name/Examples, inspect the three
   cards and preserve counts/restoration in both appearances and text sizes.
   Synthetic metadata must not be presented as official grading/content facts.

Pure tests cover identity/answer preservation, deterministic idempotence, ordered
examples, disjoint non-queue identities, unchanged seed and explicit refusal of
nine incompatible-input cases. They cannot prove rendered hierarchy, lower-study
scrolling, root persistence isolation or official mnemonic/content parity.
`LESSON-009` remains unprovided without a mnemonic; no exclusion is inferred.

## Local checks and remaining execution

Root pre-wiring `red01` exited73 during Swift compilation before any test result.
The [complete quiet output](red01-infrastructure.log) contains repeated existing
redundant-`#require` warnings and two SwiftCompile failures. Its partial xcresult
has unreadable metadata; no behavioral RED or test execution is claimed. This
coincided with disk exhaustion and a worker checkout's explicit `No space left
on device`. Root's attempted SIGINT found the build already exited; no process
was killed. One targeted repair limited only the newly created Ground checkout
to source/current acceptance paths using Git sparse checkout, preserving all
three dirty files, committed history, original evidence worktrees and local
fixture stores. Free capacity rose from516MiB to825MiB. The unchanged-test
`red02` retry was interrupted after free space fell to141MiB. Its [complete
output](red02-interrupted.log) and [result summary](red02-summary.json) are
retained: result `unknown`, zero executed/passed/failed tests. The shell exited0
after interruption; that is **not a test pass or behavioral RED**.

October11 resume follows explicit user approval for the exact build-artifact
cleanup proposal. Source/history, evidence, fixture stores and current compatible
Lesson/Review build products were preserved; capacity recovered to about11GiB.
The two failed pre-wiring attempts are not counted as verification. No third
unchanged RED rerun is planned; the first actual post-wiring execution below is
the focused correctness gate, not proof of a failing-before result.

Fresh pre-implementation Computer Use in public incognito Helium on October11:
the same official guide visibly shows the blue Ground glyph/name, Name/Examples
tabs, and ordered pink 一/One, 三/Three, 上/Above cards. The guide describes
cycling these sections before the next radical and quiz. No live lesson started.
The saved publisher illustration above remains the durable pixel source; fresh
page rendering is an inline Computer Use observation, not a stored page capture.

Root runtime wiring now applies the immutable supplement only while mapping
admitted available first-Lessons assignments. Examples/notices feed the existing
Lesson repository/ViewModel; account/catalog/Summary identities stay unchanged.
The UI adds a Dynamic Type-aware synthetic-metadata notice after Examples.
The actual-root regression checks picked Ground display, ordered example reads,
notice selection, assignment-only saved session, same-namespace reconstruction,
unchanged envelope/catalog/counts and deny-all/no-mutation observations.
First post-wiring `green01` exited65 with12 methods/24 executions:23 passed,
one failed. The [summary](green01-summary.json), [full test tree](green01-tests.json)
and [complete quiet log](green01-failed.log) retain the actual result. The new
root regression incorrectly required an empty mutation recorder after loading
and picking lessons; both actions intentionally save a local study cursor.
The corrected assertion requires exactly two successful/studying
`lessonSessionSave` records, targets940001 then940008, with final remaining
assignment940008; reconstruction requires no new record. Account-envelope
byte equality and empty external requests remain required. No product code was
changed for this correction; independent review of the assertion delta was CLEAR.
`green02` exited0 at2026-10-11T07:27:00UTC:12 methods/24 executions passed,
zero failures/skips. Read the [summary](green02-summary.json),
[complete test tree](green02-tests.json) and [quiet output](green02-passed.log).
It ran the Ground supplement5/13, initial seed2/5, actual-root coherence4/5,
and strict actual fixture-root factory1/1. Device: owned iPhone17 Simulator,
iOS26.0.1/23A8464,67109B9F-D2FE-42FD-83E0-92AAE86306DD; isolated host run
`ground-display-green02-host-20261011`, deny-all enabled. No automated UI test.
Committed strict b3eaf739 manually inspected via Computer Use on October11:
[state log](manual-test-log.md) and [post-implementation Helium comparison](comparison.md).
Glyph/examples, section jumps, default disclosure, cross-subject clearing and
relaunch restoration pass their scoped checks. Four appearance/text combinations
show examples; larger-text notice, gestures, spoken VoiceOver and orientation
remain unverified. Installation-error captures retain the old Debug-product
mistake and are not current acceptance. Independent artifact review viewed all12
originals and reconciled timestamps/reference hash/claims: CLEAR, no actionable
factual, visual or privacy mismatch. Unverified gates remain unverified.
This packet does not verify an entire inventory requirement.

Apple Swift 6.2 (`swiftlang-6.2.0.19.9`), host arm64/macOS: both new Swift files
passed `swiftc -frontend -parse -module-cache-path <unique temporary directory>`.
This is syntax parsing, **not typechecking, compilation, behavioral RED/GREEN or
test execution**. Five Swift Testing methods intend thirteen executions (four
single cases plus nine refusal inputs); these13 executions now passed in green01.
The worker itself ran no Xcode tests. Root registered and ran
`WaniKaniIntegrationTests/HermeticFirstLessonsGroundContentSupplementTests`, the
unchanged seed suite and actual-root account/display neighbors. The worker made
no production dependency or existing seed/test/UI/shared-runtime/project/index
edit; the root-only integration described above supplies runtime/UI/registration.

## Technical Analysis

- Problem: the accepted initial account deliberately lacks study content, while
  the public illustration shows a richer Ground example hierarchy.
- Solution: prepare a separate immutable Lesson-only supplement and behavior
  contracts without changing seed admission, account storage or mutation policy.
