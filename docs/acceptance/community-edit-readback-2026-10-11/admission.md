# Pure readback opt-in admission

Acceptance written before implementation, 2026-10-11, base `2d45c321c52211e7b3c8efd141a24b4ad339a447`. Scope: source/domain support for COMMUNITY-017 only. No native acceptance, root wiring or inventory promotion.

Actual argument sources inspected: `AppFlow/CommunitySpoilerFixtureSelection.swift`, `AppFlow/HermeticFixtureScriptLaunchSelection.swift`, AppContainer's `FixtureCommunityReadTarget`/`FixtureCommunityReadContent`, RootAppRuntime's `FixtureAccountScenario`, and Core's `HermeticFixtureAccountScenarioSelector.swift`. Existing script selection is `-FixtureScriptState`; Community read selectors are `-FixtureCommunityReadTarget` and `-FixtureCommunityReadContent`; spoiler selection is `-FixtureCommunitySpoilerContent`. No alternative script selector is invented.

## Acceptance

1. Without `-FixtureCommunityEditReadback`, return nil without changing or validating unrelated ordinary launches. With opt-in, require exactly one flag, exactly one `-FixtureAccount`, and root's already-resolved scenario raw value `communityLoaded`.
2. If `-FixtureAccountScenario` is present, require one occurrence with the exact `communityLoaded` value. Missing, unknown, conflicting or repeated values fail closed with a value-free error. Resolved scenario and explicit arguments cannot disagree.
3. Reject any `-FixtureScriptState`, independent of its value or script family, and Community read/spoiler selector families. This deliberately disallows composing the readback overlay with those scripts before further integration design.
4. Admitted instance allows post edits only for the compound identity Topic1003/Post1; every topic-metadata edit is denied. Root must invoke these predicates before entering the editor and again at its write-admission boundary. A pure selection value alone cannot prove runtime isolation or post-ledger topic provenance.
5. Existing editing outcomes (held, response-lost, retry) remain admissible because they supply the journey under test; no stores, keys, schemas, recorder outcomes or old source/tests change. New helper has no framework, network, storage or runtime dependency.

API: `CommunityEditingReadbackAdmission.resolve(arguments:scenarioRawValue:) throws -> Self?`. Root passes `fixtureScenario.rawValue` after its existing scenario resolution; this helper neither defaults nor constructs a runtime. Private initialization ensures normal callers obtain instances through resolution. Errors contain no supplied argument values. Root owns startup rejection, factory/editor invocation, deny-all enforcement, project registration and all native/manual checks.

## Verification

`admission-red.log`: one valid-selection test executed against a no-op resolver and failed because no admitted instance was returned. This is the missing-helper contract, not a native launch failure. An earlier macro compilation attempt omitted an inner `try`; the test now resolves before requiring the optional. The corresponding missing-binary attempt was a setup error, not RED, and remains only in ignored scratch.

`admission-green.log`: all six focused tests passed after implementation: exact compound scope, absent opt-in noninterference, account/mode/duplicate rejection, explicit scenario consistency, conflicting read/script/spoiler rejection and preserved local recovery flags. Script values are not parsed here: the presence of `-FixtureScriptState` rejects the combination even if its value is invalid. No script catalog execution or script admission is claimed.

Exact helper source compiled into a standalone WaniKani module; the exact new test file ran with Swift Testing1085 on host arm64e macOS. Unique scratch: `.local/edit-readback-admission-checks`; actual test command `.local/edit-readback-admission-checks/admission-tests`. `swiftc -frontend -parse` for the two new Swift files and `git diff --check` also passed. No existing editing source, tests, schema, guard, key, recorder, stores or earlier RED/GREEN logs changed. No production dependency, network, Xcode/Simulator/browser work or push occurred.

Root confirmed the API matches its pending factory/VM integration: resolve before fixture storage/recorders, reject the opt-in before entering a production factory, then invoke compound post/topic predicates before editor admission. Those shared changes are not in this commit and this helper's tests do not prove root enforcement. COMMUNITY-017/041 remain partial; native launch, forbidden-target interaction, recovery/readback, appearance, VoiceOver and final read-only Helium comparison remain root gates.

## Technical Analysis

Problem: the prepared readback projection requires explicit fixture selection and exclusive write admission because recorder records contain post IDs, not topic IDs. Solution: a pure closed-scope selector/predicate layer that root can invoke before composing the overlay or admitting an edit; it does not itself wire or certify those boundaries.
