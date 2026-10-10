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

Apple Swift 6.2 (`swiftlang-6.2.0.19.9`), host arm64/macOS: both new Swift files
passed `swiftc -frontend -parse -module-cache-path <unique temporary directory>`.
This is syntax parsing, **not typechecking, compilation, behavioral RED/GREEN or
test execution**. Five Swift Testing methods intend thirteen executions (four
single cases plus nine refusal inputs); none ran here. Root must register and run
`WaniKaniIntegrationTests/HermeticFirstLessonsGroundContentSupplementTests`, the
unchanged seed suite and actual-root account/display neighbors. No production
dependency, existing seed/test/UI/shared-runtime/project/index edit was made.

## Technical Analysis

- Problem: the accepted initial account deliberately lacks study content, while
  the public illustration shows a richer Ground example hierarchy.
- Solution: prepare a separate immutable Lesson-only supplement and behavior
  contracts without changing seed admission, account storage or mutation policy.
