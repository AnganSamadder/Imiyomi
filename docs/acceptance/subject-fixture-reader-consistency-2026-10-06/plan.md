# Subject fixture reader consistency — source classification

October 6, 2026. **Partial; source inspection only.** No implementation, automated
execution, website observation, or Simulator interaction was performed for this
classification. No inventory verdict is promoted.

## Source boundary

- Inspected canonical commit `a586667a326d1eb5accd3aa1f1bd255d0cbed54d`.
- Its `apps/ios/WaniKani/AppFlow/AppContainer.swift` blob is
  `1afffb8dd928f92753fa09d22801f28bdb1865df`, identical to manual product
  `e1c42339d0907682a23007f33d6cc2f1581d20a0`.
- Input observation: commit `33697e6e099b5a18b000a821cd3782dc8e148b14`,
  `docs/acceptance/confirmed-study-clock-manual-2026-10-06/README.md`, row M9.
  That QA run used ordinary authenticated `activeMidLevel` fixture arguments,
  accepted only Ground lesson 100 and Part review 10, and made no study-material
  edits. Its captures and manual claims remain attributed to that QA packet.
- Line numbers below refer to the canonical commit, not this document's older
  isolated worktree base. Canonical uncommitted project configuration was left
  untouched. No branch reset, push, browser action, or live account access.

## Classification

| Finding | Inventory IDs | Source conclusion | Status |
| --- | --- | --- | --- |
| Ground lesson note/synonym versus empty full detail | SUBJECT-013/032/033; supporting LESSON-040/042 | Confirmed fixture reader incoherence for the same account and subject 100. Lesson-only default material is not shared with the full-detail reader. This is not a deliberate subject-without-material state. | partial |
| Part readings `ぶ`, `へ`, `None` | SUBJECT-014/017; supporting SUBJECT-008 | Readers share an explicit fixture value. `None` is non-primary, non-accepted, type `nanori`; it is not synthesized by the full-detail view and is not an absent API response. Its likely intent as an absence placeholder is an inference, not an official-content observation. | partial; official semantics unverified |

### Ground: exact source chain

All AppContainer paths below mean
`apps/ios/WaniKani/AppFlow/AppContainer.swift`.

1. Lines 8016–8028 admit the ordinary active account only without dedicated
   probe/script selectors. Lines 8094–8120 append its lesson subjects into the
   browser catalog. Ground's lesson assignment 42 / subject 100 is created at
   lines 9711–9728, so Search and Lessons are discussing the same identity.
2. `makeLessonsViewModel` at lines 2264–2270 injects
   `UITestLessonStudyMaterialRepository`, as does replay at lines 2279–2286.
3. That wrapper first honors accepted overrides (lines 7733–7739), then supplies
   Ground's note `Picture the ground beneath the line.` and synonym `Floor`
   at lines 7740–7748. School 101/102 also have wrapper-only defaults at
   lines 7749–7763; they are neighboring source risks, not separately manually
   observed failures in this packet.
4. Full detail at lines 2710–2720 instead receives the mutation runtime's base
   repository. Runtime creation at lines 4906–4917 gives these repositories the
   same defaults and accepted-material storage prefix. The lesson factory obtains
   that base repository at lines 3105–3106. The `subjectID: 301` dependency-cache
   key does not restrict repository fetches to 301.
5. Base `fetchStudyMaterial` at lines 4560–4578 returns an accepted override if
   present, otherwise seeds **only 301 Room**; subject 100 returns nil. Its sync
   is a no-op at line 4558, so full-detail retry cannot discover the lesson seed.
6. `apps/ios/WaniKani/FeaturesApp/Subjects/ViewModels/SubjectDetailViewModel.swift`
   lines 932–946 fetch, sync on nil, then publish nil.
   `apps/ios/WaniKani/FeaturesApp/Subjects/Views/SubjectDetailView.swift`
   lines 750–766 faithfully renders that nil as the empty prompt.

This establishes an initial/default-seed inconsistency, not loss of an accepted
edit. Accepted explicit-empty overrides already take precedence in both paths;
any repair must preserve that precedence and the existing generation guards.
No production repository defect or accepted-write failure is established here.

### Part: exact source chain

1. AppContainer lines 8897–8910 explicitly seed browser subject 302 with all three
   readings. `None` has `acceptedAnswer: false`, unlike `ぶ` and `へ`.
2. `activeAccountReviewEntries` at lines 9187–9227 maps template 302 to due subject
   10 and copies `template.readings` at line 9221. Ordinary active composition
   also inserts those due subjects into the browser catalog at lines 8095–8120.
   Review detail retrieves the same queue subject at lines 6927–6930.
3. The dedicated `lessonReadingHierarchy` probe independently spells out the
   same `None` sentinel at lines 9612–9647. This explicit repetition supports
   placeholder intent but is not evidence of official Nanori data.
4. Full-detail `groupedReadings` at lines 987–1004 displays every snapshot reading
   under its type. Its combined accessibility label at lines 260–272 joins the
   raw strings, explaining QA's exact `ぶ, へ, None` observation.
5. `apps/ios/WaniKaniCore/Models/SubjectSnapshot.swift` lines 163–174 defines
   `ReadingSnapshot` as a string plus primary/accepted/type metadata, with no
   dedicated absence representation. Non-accepted does not itself mean absent;
   filtering all non-accepted readings would be an unjustified behavior change.

The earlier pitch fix removed fabricated graphs, not this source value. Do not
call continued plain `None` a regression in that fix. Do not invent a Nanori
reading or claim an official absence until a read-only reference establishes it.
For an ordinary synthetic persona, use actual reading records only; if an empty
reading-type group is needed, represent it as presentation state rather than a
fake reading. Keep dedicated legacy probe compatibility a separate decision.

## Bounded next acceptance and executable seam

### Confirmed Ground defect

- Fresh guarded ordinary active fixture: construct Lessons and subject-100 detail
  through the same root factory; await `lessons.load()` and `detail.load()`.
  Compare `studyMaterial` meaning note, reading note, and ordered synonyms for
  subject 100. Expected: both show the same seeded note and `Floor`.
- Cheapest regression seam is one focused Swift Testing integration method using
  the existing `RootFactoryScenarioIsolationTests` fixture-root setup, not a UI
  label test or new repository harness. It should fail on the unequal source
  snapshots before repair. This method has **not** been added or run.
- After repair, use one focused neighbor for an explicit empty accepted override
  and root reconstruction: neither reader may resurrect the default `Floor`.
  Reuse existing generation/fixture isolation checks; do not expand parser or
  corruption testing for this seed fix.
- Manual: new hermetic namespace, Today → Lessons → Ground material; return to
  Settings → Search Ground → result 100 → Notes. Compare visible note/synonym,
  Back/reopen and relaunch. Check Light/Default, Dark/Default and Accessibility
  Medium, plus representative accessibility navigation. A local fixture edit
  may exercise override behavior; no owner-account mutation is permitted.

### Part placeholder boundary

- First obtain a rendered official read-only Part reading reference in Helium,
  or record the precise browser limitation. Current M9 is native evidence only.
- Define whether an absent Nanori group is omitted or explicitly labeled absent
  from that observation. Keep `ぶ` and `へ` reading/accepted-answer semantics.
- If ordinary fixture seed correction is authorized, a single root-factory
  comparison should assert that Review and browser subject 10 preserve the same
  actual readings, with no absence word modeled as a reading. No normalization
  or grading expansion is warranted. Dedicated probe 302 remains separately
  scoped until its expected empty-state presentation is resolved.

## Technical Analysis

Ground's two native readers disagree because only the Lessons wrapper supplies
the initial material seed; accepted overrides already share storage. Centralizing
the ordinary account's initial material source is the narrow repair candidate.
Part's issue is a fixture-content/presentation distinction, not split reader
identity: a typed literal absence sentinel is copied consistently. This document
classifies both without changing their implementation or certifying parity.
