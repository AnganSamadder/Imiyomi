# Screen-transition performance

The startup “Completed” pause, Settings entry, and Progress loading all performed full-catalog SwiftData work on the main actor. Cache inspection decoded every subject, then retained only 20 preview rows. Progress decoded the catalog and aggregated account history after its network request. Review draft saves also encoded the entire recovery envelope on the main actor, with a quadratic subject lookup while constructing its local resource bundle.

## Changes

- Cache inspection uses checked counts and at most 20 subjects ordered by ID. Settings eligibility skips display subjects entirely. Manifests retain the total catalog count separately from their sample, and eligibility still checks current identity and pending work each time.
- Progress creates a fresh, autosave-disabled context inside a background actor. It reads committed catalog, assignment, and history data there and returns an immutable snapshot. Cancellation checks bracket loading and aggregation; the existing view-model generation checks remain in place.
- Level/ID reads filter in the store. Navigation reads subject identities without decoding study payloads.
- Review draft saves await background JSON encoding, then commit on the account write actor. The existing save chain and account-effect lease cover the whole operation. Atomic answer/Undo transactions and the durable format remain unchanged. Resource collection uses a dictionary while preserving conflicting duplicates for recovery validation.
- Submit freezes its attempted answer before suspension. If queued input changes it during saving, the app retains that newer draft and requires another Submit without grading. The field and Kana Chart respect the submitting guard.

## Measured baseline and scope

The before source was accepted main `f4ae158`. Measurements use real SwiftData/repository code with an isolated in-memory store containing 9,000 synthetic subjects, each with meaning/reading and example/component/part-of-speech payloads. The review encoding sample contains 1,500 rich subject resources. No production account or network session supplies these datasets.

The initial macOS Debug run measured cache inspection at 3,862 ms and Progress's largest main-actor heartbeat gap at 9,461 ms. The catalog regression failed because inspection returned 9,000 decoded rows and Progress blocked the heartbeat. Later exact results are recorded below. Elapsed processing time and heartbeat gaps measure different things. These measurements do not establish phone latency or a frame-rate guarantee.

An app-only Time Profiler recording on the isolated iOS 26 Simulator also found two cold Progress rendering microhangs, 346 and 366 ms, dominated by Swift runtime protocol-conformance work. The fixture uses 320 assignments and bypasses production store reads, so that recording cannot validate large-catalog persistence performance. The production-component tests cover that separate path. No claim is made that every cold SwiftUI or system-keyboard cost has disappeared.

## Verification

Product source is commit `7d858a1`, rebased onto accepted main `8d21027` from PR #203. Final integration additionally makes the high-workload selector explicit and asserts 200 queued questions.

- macOS production-component run passed 28 XCTest checks and 19 Swift Testing checks. Cache preview inspection measured 6.03 ms, eligibility inspection 0.14 ms, Progress main-actor maximum gap 6.39 ms, and rich draft-save maximum gap 6.37 ms. Progress took about 1.35 seconds in the background. Navigation identity projection still took about 366 ms over all 9,000 rows; the change removes detail decoding there but does not claim a sub-frame full-catalog lookup.
- iOS 26.0.1, iPhone 17 Pro Simulator production-component run passed 10 checks with zero failures/skips. Cache preview inspection measured 3.44 ms, eligibility 0.12 ms, Progress main-actor maximum gap 7.64 ms, and draft-save maximum gap 7.64 ms. Progress completed in about 1.28 seconds. This hostless target used the actual production repositories and an isolated synthetic SwiftData store.
- Native fixture run passed 34 unit checks and six UI journeys with zero failures/skips. It exercised save ordering, atomic grading/Undo transitions, account drain, cache admission, route-entry cancellation, composition, and light/dark/largest-text input. The first tab scenarios used the default mid-level fixture because the legacy selector did not recognize `highWorkload`. The final three-case integration rerun uses the explicit selector, verifies 200 questions, and passed in light/dark/Accessibility XXXL on the latest main.
- The new controlled-save regression failed four assertions before the answer-freezing fix, then passed. It confirms that a changed draft receives no grade, becomes durable, and can be explicitly resubmitted. The rich-session save test also requires the main actor to make progress while the actual repository save remains outstanding, and verifies byte-identical canonical JSON.
- All three native wrappers passed their runtime-warning and denied-transport checks. `make -C apps/ios generate` restored canonical generation. The broad legacy test target was not certified by these focused runs.
- T3 Device-panel manual acceptance used the explicit high-workload fixture with actual process readback of all three isolation environment fields. Today, Progress, Settings, review keyboard entry/dismissal, and draft reentry were exercised. The three UI screenshot variants were inspected. Largest text retains pre-existing clipped header content when scrolled with the keyboard; this is not a full accessibility acceptance.

Local result bundles are `native-after.xcresult`, `core-native.xcresult`, and `integration.xcresult` under the task checkout's ignored `.local/performance`. The final app-only trace still reports one cold Settings microhang of 299 ms dominated by Swift runtime conformance work. Its navigation sequence differs from the earlier trace, so their totals are not a matched performance comparison. That remaining first-entry rendering cost is not attributed to the now-background store read.

The native fixture run uses `Scripts/test.sh` with explicit focused minima, a dedicated Simulator, denied transport, and synthetic account namespaces. Its selected tests exercise draft-save ordering, pre-grading persistence, Undo, Wrap Up, account-effect draining, cached-account admission, route-entry refresh/cancellation, native input composition, tab reentry, and keyboard dismissal. UI scenarios cover light, dark, and Accessibility XXXL.

Production-component contracts construct only explicit in-memory stores and injected fake transports. They run separately from the fixture-root process, which correctly rejects production dependencies. Host execution uses `scripts/probe-network-denial.py` under the OS network-deny sandbox. Local generated source selections keep unrelated retired test types outside these focused builds; canonical project generation is restored afterward. The two new production-component suites join the existing exclusions from the fixture-host scheme, where constructing production persistence is intentionally forbidden.

## References and limits

The public [WaniKani Level Progress guide](https://knowledge.wanikani.com/widgets/level-progress/) was inspected through the T3 browser. Counts, permanent passed status, and native navigation remain unchanged. [Apple's responsiveness guidance](https://developer.apple.com/documentation/xcode/improving-app-responsiveness) informed the explicit actor boundary for non-UI work.

Raw logs, traces, result bundles, the supplied personal recording, and local orchestration files remain ignored. This change does not install a phone build. Hardware latency, spoken VoiceOver, and orientation coverage are outside this verification.
