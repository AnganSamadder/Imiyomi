# Writable topic1003 Top Replies fixture source QA

Scope: the root community-composer-integrated-20261011 uncommitted two-file delta only: 15 added RootAppRuntime lines and 31 added test lines. Read relevant fixture read/filter branches and container construction, plus the complete repeated-topic-manual-before.md. No jobs/builds, native UI/Simulator/Xcode/Helium/network, product/shared/registry edits, commits, or push. This report is the only reviewer-owned write and lives in the existing isolated composer tree. Skills: code-review, change-safety, swift-testing-pro.

Exact root Git blob hashes reviewed:

- apps/ios/WaniKani/AppFlow/RootAppRuntime.swift: `764db40bb7813074d5337a85efe90b111cc01d0f`
- apps/ios/WaniKaniTests/FixtureIsolation/RootFactoryScenarioIsolationTests.swift: `bcbfbec3373440f9c53a2a0fce8965651ca0aa95`
- docs/acceptance/community-composer-insertion-2026-10-11/repeated-topic-manual-before.md: `47d1ffe166829fd3ac7da52fd7eca1ebce717459`

## Finding

P2 — Select the scenario implemented by the new filter branch.

`RootFactoryScenarioIsolationTests.swift:3589` creates the container with `makeFixtureContainer(runID: runID)`. That helper defaults its scenario to `.activeMidLevel` (line4059), emits that scenario in root arguments, and `makeCommunityRepository` forwards `fixtureScenario` unchanged to `FixtureCommunityRepository`. The new branch at `RootAppRuntime.swift:2988` requires `.communityLoaded`; its fallback also admits Top Replies only for that scenario and paritytopic9001 (or an explicit spoiler overlay). Therefore the test's `fetchTopic(id:1003, filter:.topReplies)` throws `DiscourseError.invalidResponse` before reaching any projection/hermetic assertions. This test does not exercise the repaired writable communityLoaded fixture as authored.

Smallest correction:

```swift
// Before
let container = makeFixtureContainer(runID: runID)
// After
let container = makeFixtureContainer(scenario: .communityLoaded, runID: runID)
```

This is source-traced; no failing test execution is claimed.

## Reviewed safety facts

The production delta is fixture-only and admits exactly communityLoaded/topic1003/no-spoiler-selection. It delegates once to the existing unfiltered read, so read preparation occurs once and existing failure semantics are not bypassed. It then preserves the exact topic, full ordered stream, first original post including raw body/edit permission, reply/edit-metadata permissions and related topics. The value projection does not write fixture state or invoke any mutation/client/session factory. The unchanged overlay and9001 branches remain below the new gate; other unsupported Top Replies IDs continue to reject. This is a declared deterministic prefix projection, not evidence of live server ranking.

The test's assertions are otherwise useful: All→Top→All, exact topic/stream/post/raw/permission preservation, unsupported1004 rejection, and empty mutation/edit/external-request ledgers. Unique run ID and existing cleanup preserve isolation. Fixing its scenario is required before execution can validate those assertions.

The retained manual baseline truthfully records the previous app's repeated-frame Back arriving at an unsupported Top Replies fixture. It distinguishes preserved navigation/filter state from unavailable content, and does not claim a presenter failure or post-repair UI result. Its required repair matches this source scope.

## Verification limits

Root reports native build blocked by2.7GiB available disk; only syntax parsing/diff checks have been performed for this new delta. No native RED/GREEN, compiled/installed candidate, successful repeated-topic Back/reopen/relaunch, live ranking, website comparison, VoiceOver, swipe, or whole UI acceptance is established by this review. The source gate is narrow; the authored test setup still requires correction.

## Technical Analysis

Problem: the new test relies on a default study scenario that does not satisfy the fixture branch it is meant to test.

Solution: explicitly select communityLoaded in that test, then run its focused native contract when the root's build lane is available. No product defect was identified in the bounded projection itself.

## Correction disposition — one-line recheck only

Verified the new method now calls `makeFixtureContainer(scenario: .communityLoaded, runID: runID)`. Current exact root blobs are Runtime `764db40bb7813074d5337a85efe90b111cc01d0f` (unchanged) and test `6743d32b100dfda4b798518e4ea2a23f9ab23384`. The P2 setup finding is resolved in source; the original finding and original blob record above remain historical. No broader review was repeated. Root reports syntax parse and diff checks exited0 after correction; this reviewer did not execute them. Scoped source CLEAR after the correction, with native execution and repeated-topic manual acceptance still pending and no RED/GREEN or UI pass inferred.
