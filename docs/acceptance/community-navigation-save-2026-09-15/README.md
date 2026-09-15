# Community navigation-save recovery

Scope: COMMUNITY-020 and COMMUNITY-033. Opening a topic after a synthetic local navigation-save failure keeps the topic usable and exposes Retry. Retry clears the warning, and the saved topic survives same-partition relaunch. These checks accept that bounded existing behavior; both complete inventory items remain partial. This slice adds a focused UI regression, not production code.

## Source and isolation

Accepted product source: `824a42bd578ffc53c011ddba1f6fe61e86b1076e`. Installed app dylib SHA-256: `18d6abd2ea440a222a2fe0a04c859c3fe51fc6a1775b98f3571a18656896fe47`. The source is unchanged from the product used in the [previous Community navigation packet](../community-navigation-2026-09-15/README.md); PR112 changed only tests and evidence.

Device: owned iPhone 17 Simulator, iOS 26.0.1, portrait. Manual fixtures used explicit fixture authentication, scenario `communityLoaded` and fresh isolated namespaces. Actual process arguments and only the three allowlisted environment fields were inspected before interaction:

```text
-UITesting -FixtureAccount -FixtureAccountAuthenticated
-FixtureAccountScenario communityLoaded
-FixtureCommunityNavigationSaveFailureOnce
WANIKANI_UI_TESTING=1
WANIKANI_NETWORK_DENY_ALL=1
WANIKANI_UI_TEST_RUN_ID=<isolated synthetic namespace>
```

Initial Light/Default process 76219 used namespace `canonical-community-navigation-save-20260915`. Same-partition relaunch 77086 omitted the failure flag and used `UICTContentSizeCategoryAccessibilityM`, Dark appearance. A separate Dark/Accessibility Medium process 82559 used namespace `canonical-community-navigation-save-axm-20260915` and the failure flag. No reset was used for these manual runs.

The failure flag re-arms on process construction. Omitting it on relaunch deliberately tests successfully saved navigation, not durable consumption of a fault-injection flag. Retry saves the latest in-memory path and filters; it is not a frozen retry of the initial failed destination. The manual path stays on topic 9001 with no requested post and the All filter.

The first namespace's network-violation marker was absent in the freshly resolved app data container at 07:43 UTC. Marker absence is a limited check, not exhaustive network proof. No live owner-account mutation, real token or private endpoint was used. All screenshots contain synthetic data.

## Official website reference and comparison

Reuse the public, signed-out Helium Computer Use observations from September 15, 07:12–07:15 and final sequential comparison at 07:23 UTC in the [previous packet](../community-navigation-2026-09-15/README.md#website-comparison-through-helium). The observed [Welcome topic](https://community.wanikani.com/t/welcome-to-the-wanikani-community-please-read-this-first-%E2%9C%A8/8), its Related topics table, [child topic 67575](https://community.wanikani.com/t/just-a-simple-question/67575) and browser Back establish topic identity, content replacement and parent navigation. Those rendered observations remain applicable to unchanged production code.

The native topic retains its title, discussion content and navigation while a local persistence warning appears above Discussion. The warning is a native storage-recovery adaptation, not a website error screen that was observed live. Its heading explains the failure, its body distinguishes an open topic from saved navigation, and Retry names the affected action. The read-only website session cannot establish this native storage failure or successful local relaunch. Those behaviors are fixture-verified only. No new live transient or website screenshot is claimed. The previous packet records why native-app Computer Use screenshots could not be saved as website files.

## Manual interaction log

All dates are September 15, 2026, UTC. These are screenshots of manual interactions, not XCTest attachments. CUA supplied visible taps; the Simulator touch tool supplied one swipe for the larger-text root. App accessibility contents were unavailable through CUA, so this is not a VoiceOver or accessibility-tree pass.

| IDs / time | Navigation and expected result | Observed behavior / evidence |
| --- | --- | --- |
| 020, 033 / 07:41–07:42 | Light/Default fresh Community root; tap topic 9001 at host (185,605). Expect failed navigation-save recovery without discarding the open topic. | Navigation Not Saved, explanatory body and Retry Saving Navigation are fully visible without rescue scrolling. Topic title and 5 shown of 6 posts remain present. [01](COMMUNITY-033-01-light-default-navigation-unsaved.png), captured 07:41:57.494. |
| 020, 033 / 07:42 | Tap Retry at (136,475), without changing the destination or filter. | Warning clears; topic 9001 and its 5-of-6 post progress remain. No duplicate ordinary-topic capture. |
| 033 / 07:42–07:57 | Relaunch the same namespace without the failure flag, at Dark/Accessibility Medium. Inspect the preserved process after the owner unlocks the Mac. | Computer Use was blocked by the lock at 07:43, so launch alone was not credited. At 07:57, the same guarded process visibly restored the parent topic and 5-of-6 progress with no save warning. [02](COMMUNITY-033-02-dark-axm-saved-topic-restored.png), captured 07:57:42.083. No reset or second restart was needed. |
| 020, 033 / 08:01–08:02 | New Dark/Accessibility Medium namespace with failure flag; one forward swipe (250,760)→(250,210) reveals the first topic; tap it at host (177,337). | Settled topic shows the complete warning, body and Retry button above Discussion; title wraps. [03](COMMUNITY-033-03-dark-axm-navigation-unsaved.png), captured 08:02:07.665. The scrolled title's first line lies partly under navigation chrome; this capture does not certify top-of-page title placement. |
| 020, 033 / 08:02–08:03 | Tap Retry at (178,573); inspect, then tap Back at (53,183). | Warning disappears while the same topic and 5-of-6 progress remain. Back returns to the topic list at its prior scrolled position. A later Done tap was not followed by a separate settled-screen inspection in this slice; actual dismissal is covered by the previous packet, not newly claimed here. |

No keyboard is relevant to this route. Light/Default and Dark/Accessibility Medium cover the error layout and recovery; this is not a full appearance/orientation matrix. Dark system status-bar contrast remains visibly poor, as recorded in the previous packet. No new contrast-audit, spoken VoiceOver, full touch-target or rotation pass is claimed.

## Focused automated evidence

The new `test_communityNavigation_whenSaveFails_retryPreservesTopicAcrossRelaunch` explicitly selects fixture authentication, deny-all networking and a fresh namespace. It checks usable topic content and reachable Retry/Done during failure, taps Retry, checks content retention, terminates, removes only the failure/reset flags, relaunches in the same namespace, then verifies saved topic identity/progress and Back availability without the warning.

`focused-navigation-save.xcresult`: exit 0, one passed, zero failed/skipped, test duration 49.5957089663 seconds; finished 08:04:51.214 UTC. Full quiet build/test log and result summary/tree were read. The command used `WaniKani-LocalKeyboardAudit`, `StrictFixtureAudit`, the owned Simulator, one destination with parallel testing disabled, and only this test. App/core/UI-test compilation succeeded; the log contains the existing manual-target-order warning. Final test-source Git blob: `d4d1bc8dad7bab7608b63873d2440599e7384e6f`.

The test's explicit launch configuration was source-reviewed, but its short-lived actual app processes ended before the three-field environment snapshot was collected. Do not substitute that configuration for a newly captured actual-process admission check. The manual processes above have the separate actual-argument/environment verification. Raw output remains ignored in `.local/project-ops/community-navigation-save`.

The existing lower-level `CommunityRepositoryTests/test_navigationPersistence_whenSaveFails_keepsCommittedBytesAndRetriesLatestPath` was source-inspected, not rerun. It specifies preservation of committed bytes through failure and retry of the latest child path/filter. The new UI check does not replace that distinct contract. No production red/green claim applies because the manual baseline already passed; no full suite or clean build is claimed.

## Review and remaining gates

One independent reviewer inspected the test diff and all three synthetic captures, finding no blocking issue. The partial hero viewport, lack of a new Done result and distinction between source-inspected lower-level contracts and executed checks remain explicit. No inventory verdict or inherited subgate is promoted. Remaining whole-item gaps include other save/reset failures, filter/post-anchor restoration, comprehensive account-scope permutations, live transient comparison where observable, Dark status/tab-bar contrast and spoken VoiceOver. The inability to observe a website local-save transient does not excuse safely obtainable native checks. No exclusion is approved or inferred.

**Technical Analysis:** The existing navigation persistence keeps the in-memory topic on save failure and exposes an explicit retry. Successful retry writes the current snapshot; a fresh process restores that snapshot. This slice records manual acceptance and adds a regression across that process boundary without changing production persistence or fixture isolation.
