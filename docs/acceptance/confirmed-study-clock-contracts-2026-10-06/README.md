# Confirmed study clock — bounded integration

October 6, 2026. Automated source boundary only; manual acceptance is pending. The [initial routed clock failure](../active-seed-clock-contracts-2026-10-06/README.md), [clock design](../fixture-clock-coherence-2026-10-06/plan.md) and prior manual failures remain preserved. No inventory verdict or website/appearance/accessibility gate is promoted here.

Ordinary active and high-workload fixture roots now admit an explicit account profile with a fixed January 15, 2025, 16:00 UTC study date and Gregorian/UTC calendar. Actual Lesson and Review factories use that date for the first completion/submission intent; restored intents retain their original date. Retry deadlines, cooldowns and operational persistence clocks still advance independently. Dashboard, Progress and Lesson allowance use the admitted account date/calendar. Freshness is not advanced by an accepted study action.

Old namespaces are not remapped. A new profile rejects an incompatible account envelope or legacy Lesson/Review keys before rewriting bytes. Direct Lesson session load, save and discard also admit the account projection first. Nil-profile legacy paths retain their existing behavior. This is not a general migration, crash-atomicity or production SRS scheduling proof. Extra Study clock semantics and other diagnostic/persona paths remain outside this repair.

## Focused result chronology

Root owned the only expensive lane: StrictFixtureAudit on device 67109B9F-D2FE-42FD-83E0-92AAE86306DD, iPhone 17 / iOS 26.0.1 (23A8464), default-deny transport, isolated fixture run IDs and unique result paths. Complete logs and structured outputs were read.

| Run / UTC | Observed result |
| --- | --- |
| study-clock-integrated-20261006, 18:42:42.133–18:43:38.564 | Exit 65; zero tests executed. Existing MockLessonSessionRepository was absent from this target. One targeted source registration repair and explicit Sendable clock closures addressed the compiler failure. This is not a behavior failure or pass. |
| study-clock-repaired-target-20261006, 18:45:19.011–18:46:31.271 | Exit 0; 8 methods / 14 executions pass. Profile refusal/round-trip, default and opt-in Review clocks, Lesson intent/retry restoration, actual routed factories, active readers and strict root isolation. |
| study-profile-reader-red-20261006, 18:47:58.932–18:48:56.203 | Exit 65; setup crashed before the intended reader because the test used a non-enum scenario spelling. One scoped repair uses the actual activeMidLevel raw value. No reader behavior conclusion from this run. |
| study-profile-reader-behavior-red-20261006, 18:49:38.338–18:50:26.100 | Exit 65; one method fails five assertions. Actual Lesson reader quarantined/deleted preserved corrupt bytes before account-profile admission. |
| study-clock-final-20261006, 18:50:56.769–18:52:06.017 | Exit 0; 11 methods / 21 executions pass, zero failures/skips/expected failures. Adds the actual direct reader refusal, four legacy relationship selectors and both confirmed subject-detail readers to the preceding clock checks. |

Final tested source blobs:

- AppContainer.swift: 1afffb8dd928f92753fa09d22801f28bdb1865df
- project.yml: 54b9728b3366cc66fdb16f9b511454108d2cda1c
- FixtureStudyProfileAdmissionTests.swift: d508dcfd3018339ee67b50891669e20dacba5d78
- RootFactoryScenarioIsolationTests.swift: 4b5de9d20ab1c80698e0087831aee46e789103f6
- LessonStudyClockTests.swift: 006e28506a71c80c5ae67a42f56a933c8b36d652

Base 89d64dd9 plus scoped changes packaged with this report. Review/Lesson optional APIs and initial contracts were committed separately immediately beforehand. Project generation used XcodeGen. Exact outputs: [compile summary](target-compile-summary.json), [compile tree](target-compile-tests.json), [first green summary](first-green-summary.json), [first green tree](first-green-tests.json), [setup summary](reader-setup-summary.json), [setup tree](reader-setup-tests.json), [reader red summary](reader-red-summary.json), [reader red tree](reader-red-tests.json), [final summary](final-summary.json), [final tree](final-tests.json). Matching logs/results remain ignored under .local/project-ops.

No new manual app installation, XCUITest, full suite or final clean build. The preserved 185 QA product, devices and old namespaces were not overwritten. A committed Debug build and fresh-namespace manual clock/active-account validation are next. Search dismissal, full appearance/VoiceOver and remaining parity requirements are still incomplete. No live account mutation, push, main or guardrails change.

## Technical Analysis

The routed study path stamped wall time into an account whose dashboard used a fixed synthetic date. Separating study intent from operational time preserves retry semantics and lets every admitted account reader use the same day. A direct Lesson persistence reader initially bypassed admission and damaged incompatible saved state; the reproduced five-assertion failure led to three admission guards. Final focused checks pass, but they do not substitute for the pending native interaction and official rendered-site comparison.
