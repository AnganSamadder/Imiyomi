# COMMUNITY-017 fixture readback manual evidence

Actual manual interaction verified the scoped plain-text edit on Topic1003/Post1. Save accepted `Readback verified.` locally. Done dismissed the sheet, the reader showed the new body beside the local edit receipt, and the next editor showed the new Original. Cancel, leave/reentry, and a same-namespace cold launch retained the body. Topic1004's reused Post1 stayed unchanged and offered no edit control or false accepted receipt.

This is fixture verification, not live Community editing verification. COMMUNITY-017 as a whole remains partial. COMMUNITY-041, topic metadata editing, production writes, authoritative server cooking, and spoken VoiceOver remain unverified.

## Identity and safety

- Product source `214a8f735004eb5be93a137cf505bb5a97a4a62f`. Evidence base `cddaeffc5f4df4431ea0957845e921157d2a00b3`.
- Installed `WaniKani.debug.dylib` SHA256 `cc8766434215856c8c5cd0359efd6095d76cb5cd1e0ef6f9beaddbb803a6a080`, independently checked before interaction and after restoration. Root supplied the matching source/build pin.
- Development simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, WaniKani Platform Gate 20260924, iPhone 17, iOS 26.0.1/23A8464, portrait. Simulator chrome abbreviates the runtime as iOS 26.0. The exact model/runtime pin comes from root's assigned lane.
- Primary namespace `community017-after-preview-manual-20261012-01`. Actual PID2439, same-namespace cold PID7472, final restored PID9877.
- Separate recovery namespace `community017-after-preview-recovery-20261012-01`, PID8394. Its only extra selector was `-FixtureCommunityEditResponseLostNotAcceptedOnce`.
- Every launch used `-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario communityLoaded -FixtureCommunityEditReadback -AppleLanguages (en) -AppleLocale en_US`. Named process guards independently matched `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and `WANIKANI_UI_TEST_RUN_ID` for the corresponding namespace.
- No build, install, Xcode test, reset, store deletion, credential access, production dependency, live forum write, push, or PR operation occurred. Owner simulator4347, owner namespace, pinned Reviews app, and earlier stores were untouched.
- Agent model `gpt-6.1-sol`, high reasoning. UI lease released to root at approximately03:07UTC October12. Inspector pointer scope was read as off; no Inspector selection, audit, or action ran.

## Retained evidence

[manual-log.md](manual-log.md) records actual actions, unsuccessful inputs, transitions, and guard checks. [manifest.json](manifest.json) lists 26 original unedited 1206×2622 simctl PNGs with UTC capture times, SHA256, namespace, appearance, and text category. The dates describe host capture time, not the simulator's displayed clock. Screenshots alone do not prove interaction.

Evidence validation parsed the manifest and checked all 26 original PNG SHA256 values, byte sizes, and the exact file inventory. `sips` confirmed every original is 1206×2622. Local image inspection also confirmed cold-restored body13, foreign denial15, and large-text body+receipt22 match the observed states. `git diff --check` passed. These checks validate the packet, not additional product behavior.

Four-mode coverage uses the primary run's updated Original/Draft and body, plus the separate recovery run's accepted sheet and reader receipt. These are distinct namespaces, not a stitched single-run assertion.

| Family | Light/default | Dark/default | Light/Accessibility Medium | Dark/Accessibility Medium |
| --- | --- | --- | --- | --- |
| New Original and Draft | 05 | 06 | 09 | 08 |
| Accepted success sheet, recovery | 18 | 19 | 21 | 20 |
| Updated reader plus receipt, recovery | 25 | 24 | 22 | 23 |

Default text means simctl `large`, which was queried before mode changes. Accessibility Medium means `accessibility-medium`. Primary body-only reader captures07/10/11 follow re-edit Cancel and do not show a receipt. Primary immediate body+receipt is04; cold body and next Original are13/14; foreign-topic denial is15; final primary readback is26.

At Accessibility Medium, Original and Draft wrap without losing the exact body, and Cancel/Save stay at the top. The changed reader body, Edit, and receipt fit together after the exposed receipt target brings them into view. The editor's validation footer falls below the first viewport; no gesture-based footer reachability pass is claimed. The visible keyboard accessory Done dismissed focus in both manual runs. No software key grid appeared, so no software-keyboard layout pass is claimed.

## Remaining limits

One reader wheel input caused no visible movement. Exposed app accessibility targets did bring content into view and opened Edit. This does not prove ordinary touch scrolling, and it does not establish a product scroll defect.

The primary reader's local receipt was present immediately after success, then absent after reopening and cancelling Edit. The accepted body persisted through Cancel, reentry, and cold restoration. The receipt is not claimed to persist across those later transitions.

No representative spoken VoiceOver session ran. The native app accessibility subtree was available and supplied body values, edit controls, recovery actions, and permission text, but those observations are not a VoiceOver pass. Landscape, measured hit targets, the accepted-refresh read-failure UI, and held-request cold recovery were not exercised. The recipe admits no combined same-topic accepted-refresh read-failure flag; no substitute selector was invented.

The preexisting six native contracts at source214a8f73 remain separate evidence. This worker ran no automated test and adds no static-label test credit.

## Official website comparison

[website-comparison.md](website-comparison.md) records the fresh signed-out Helium observation, actual scroll, final comparison, and the exact live-mutation boundary. The public topic's data is different from synthetic Topic1003; comparison covers reader structure and action context only.

## Technical Analysis

Problem: Native contract results did not establish rendered Save→Done delivery, updated reader content, next Original, or same-store manual restoration.

Solution: Used the existing guarded app with actual CUA accessibility clicks, fresh-pixel taps, text input, and sheet navigation. Retained original PNGs and a bounded recovery sample. No source code changed. The unslop skill shaped only the written evidence, and the worktree skill kept it separate from root's source and registry work.
