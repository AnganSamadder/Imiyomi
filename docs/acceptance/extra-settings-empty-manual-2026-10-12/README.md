# Empty Extra Study and Settings confirmation manual evidence

The ordinary `newUser` fixture showed three zero, disabled Extra Study cards and the full read-only note in Light/Dark at default and Accessibility Medium text. Actual taps on each visible default-size card opened no study. Native Back returned to Settings. A same-namespace cold launch reconstructed Today 0/0, then three zero Extra Study queues.

Warm reentry after elapsed work showed an unavailable Recent Mistakes count and Refresh button. This is consistent with the source's five-minute freshness limit, not a demonstrated account or queue defect. The exact runtime deadline and manual Refresh recovery remain unverified. Do not label warm reentry "unchanged zero."

This packet supports EXTRA-005, EXTRA-011, SETTINGS-011, and only the declared-empty fixture startup/reconstruction portion of AUTH-012. It does not close any whole ID.

## Identity and isolation

- Date UTC: October 12, 2026. Model: GPT-6.1-Sol HIGH.
- Product source: `1a3ce7711c54f84c56207ef313a037d419f6b779`.
- Evidence base: `41a99e987206711037f45508e13575c1c4adc368`.
- Evidence branch: `test/extra-settings-empty-manual-20261012`.
- Installed and retained debug SHA256: `cf734b283de2f37f162e717f6d38b226ce866ccdf7c11f236909321cb1765b17`.
- Assigned Simulator: `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, WaniKani Platform Gate 20260924, iPhone 17, iOS 26.0.1 / 23A8464, portrait.
- Namespace: `extra-settings-empty-manual-20261012-1a3`. Initial PID 55853; same-namespace cold PID 61089.
- Exact arguments: `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario newUser -AppleLanguages '(en)' -AppleLocale en_US`.
- Before input, appearance/text changes and termination, completed read-only checks verified actual PID/arguments, `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, exact `WANIKANI_UI_TEST_RUN_ID`, and installed debug hash. No script, legacy authenticated-root, initial-route, or handoff flag was added.

All interactions used documented Computer Use APIs. The only app lifecycle action was the assigned guarded terminate/relaunch. Appearance/text changes and original screenshot exports used scoped simctl commands. No installation, build, automated test, source edit, live account write, accepted sign-out, reset, store inspection, private website visit, permission change, PR, or push occurred. The owner device, pinned Reviews app, Subject namespace and earlier stores were untouched.

## Four-mode captures

| State | Light/default large | Dark/default large | Light/Accessibility Medium | Dark/Accessibility Medium |
| --- | --- | --- | --- | --- |
| All empty cards and note | 01 | 02 | 06, after actual AX reach | 07, retained reached viewport |
| App Settings confirmation | 10 | 11 | 09 | 08 |

Numbers refer to the original PNG sequence in [manifest.json](manifest.json). Enlarged content became visibly reachable after AX click on the note, then Recent Lessons. One wheel and one drag did not move the viewport. This proves the reached visual layout, not ordinary touch-scroll behavior.

The confirmation rendered as a native popover. Its title, privacy message, and Continue action were readable in all four modes. It did not render a visible Cancel button. Its dismiss region exposed a `Cancel` secondary action, which returned to Settings before Continue, after reopening, and after cold launch. Cancellation was exercised in Dark/default and post-cold Light/default, not separately in both enlarged modes.

Continue was exercised exactly once after guard verification. Settings remained visible and no OS browser appeared. At this product source, NativeRootView's fixture OpenURL action returns `.handled` and records the denied handoff locally. The manual result supports only that fixture boundary; it does not prove runtime audit counts, a real browser handoff, website preferences, or credential handling on a live account.

## Evidence and remaining limits

[manual-log.md](manual-log.md) records actual steps and freshness bounds. [website-comparison.md](website-comparison.md) records fresh public Helium observations. The manifest records each original PNG's UTC capture-completion time, SHA256, bytes, dimensions, mode, PID, IDs, and result.

The [independent review](artifact-review.md) inspected all18 originals, exact source and action log once. It is scoped clear to retain this partial packet, not whole-ID acceptance. No product change or repeated test campaign was requested.

Read-only Ruby validation passed for all 18 PNGs: complete inventory, sequence, SHA256, file sizes, PNG IHDR dimensions, and UTC file times matched the manifest. Local original-image inspection confirmed representative enlarged cards, confirmation, and stale-count captures. Staged whitespace validation passed. No native automated result is counted as manual evidence.

VoiceOver speech/focus traversal was not observed. Computer Use supplied AX text and screenshots but no spoken-output channel; no microphone permission or accessibility-service changes were made. AX semantics are not a spoken VoiceOver pass. No numeric contrast measurement was performed. Disabled cards were visibly muted, with no observed clipping at the reached viewports.

Cold launch proves visible fixture reconstruction, not real new-user authentication, storage byte preservation, or restoration of the previous navigation/dialog stack. Active study, error/offline retry, landscape, other devices, optional Sign Out Cancel, and live empty-site appearance remain unverified.

UI/native lease released at `2026-10-12T05:28:45Z`. Final PID 61089, Settings after cold confirmation Cancel, Light/large/portrait. Helium remained on the public guide in Incognito after reload and actual scroll. No further UI/native action followed release.

## Technical Analysis

**Problem:** Current manual evidence needed the ordinary all-empty fixture layout, disabled controls, native Settings path, handoff confirmation, and cold reconstruction. Long elapsed work can expire the rolling Recent Mistakes count, so zero-only reentry would overstate the result.

**Solution:** No code change. Retain actual manual actions and 18 original PNGs, separate visible AX reach from gesture scrolling, preserve the freshness transition, and limit handoff/auth claims to the guarded fixture.
