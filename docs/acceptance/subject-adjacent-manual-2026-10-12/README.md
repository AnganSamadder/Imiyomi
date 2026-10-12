# Subject adjacent error and retry, manual evidence

Actual manual interaction verified Room's adjacent-only 503 error and section Retry on the committed fixture. Room stayed loaded. Retry cleared the error and revealed Next → 台所, Kitchen. The actual Next action opened Kitchen, native Back returned to recovered Room, and a same-namespace cold launch restored Room with the Kitchen link and no further Retry. Catalog and Today counts stayed unchanged.

Primary ID SUBJECT-043 and supporting SUBJECT-031 remain partial as whole requirements. This packet covers one guarded immediate failure/retry journey, not every error mode, real-account ordering, or production transport.

## Identity and bounds

- Product source and evidence base `1a3ce7711c54f84c56207ef313a037d419f6b779`. Root's separate native GREEN evidence commit was `8820f05d`; this worker ran no automated tests.
- Installed and retained debug dylib SHA256 `cf734b283de2f37f162e717f6d38b226ce866ccdf7c11f236909321cb1765b17`. Independent checks matched both before input, and the installed hash matched again before cold launch and release. Root supplied the source/build mapping.
- Assigned development simulator `67109B9F-D2FE-42FD-83E0-92AAE86306DD`, WaniKani Platform Gate 20260924, iPhone 17, iOS 26.0.1/23A8464, portrait. Root verified the exact model/runtime; CUA selected the matching window, whose chrome abbreviates iOS 26.0.
- Namespace `subject-adjacent-manual-20261012-01`, initial PID 44636, cold-restored PID 46960. Exact selector `read.subjectDetailAdjacent.initial.immediate.fail-once-server-503.noPriorData` under ordinary authenticated `activeMidLevel` fixture arguments. No legacy diagnostic root or initial-route flag.
- Named process guards matched `WANIKANI_UI_TESTING=1`, `WANIKANI_NETWORK_DENY_ALL=1`, and the exact `WANIKANI_UI_TEST_RUN_ID` before input, before cold launch, on the new process, and at release.
- No note, synonym, audio, resurrection, lesson/review, live account, or other mutation action ran. No build, Xcode test, reset, install, direct store inspection, store deletion, permission change, or service reset occurred. Owner simulator4347, pinned Reviews preview, closed stores, and old namespaces were untouched.
- Model `gpt-6.1-sol`, high reasoning. Sole UI lease released at 04:45:29UTC October12. Final app was Today, Light/large, portrait, PID 46960, 3 lessons/12 reviews, with no pending action.

## Evidence

[manual-log.md](manual-log.md) records actual actions, guard checks, transitions, and unsuccessful input. [manifest.json](manifest.json) pins 16 original unedited 1206×2622 PNGs with UTC capture times, hashes, sizes, modes, and process IDs. The timestamps describe host capture time, not the simulator's displayed clock. Screenshots alone are not interaction proof.

Packet validation parsed the JSON and verified all 16 SHA256 values, byte sizes, ordered sequence00–15 and exact image inventory. `sips` confirmed every original dimension. Local image inspection also checked error05 and cold-restored Room13 against the observed states. These are evidence-integrity checks, not additional product tests.

| Family | Light/default | Dark/default | Light/Accessibility Medium | Dark/Accessibility Medium |
| --- | --- | --- | --- | --- |
| Room identity plus isolated 503 and Retry | 02 | 03 | 05 | 04 |
| Room identity plus recovered Kitchen Next | 09 | 08 | 06 | 07 |

All four error modes were observed before consuming Retry. A fresh-pixel Retry tap in Light/Accessibility Medium produced the transition, not a label assertion. The recovered four-mode captures came from that same process and namespace. Default text was independently queried as `large`; Accessibility Medium was `accessibility-medium`.

Error wording, 503 detail, and Retry fit without clipping in the inspected viewports. Room's identity and recovered Kitchen link stayed visible in all modes. Native Next/back captures10/11 establish the declared fixture route. Context jump12 shows the sentence, selected usage pattern and combinations, and component cards after recovery. Cold Room13, catalog14, and Today15 record restoration and unchanged visible counts against baseline00/01.

The immediate Retry accessibility diff removed only the adjacent error/Retry elements and added Kitchen Next. Room's primary content, notes/synonym labels, patterns, and Guru1/date semantics remained available. This does not establish internal request counts or exact model equality; those are separate native-contract checks.

## Limits

One wheel scroll delivered no visible movement. The actual Context jump and exposed identity target moved the viewport. Ordinary touch scrolling remains unverified; this is not evidence of a product ScrollView defect. The identity target returned the viewport to the top before cold launch, so this packet does not claim arbitrary scroll-offset restoration.

Spoken VoiceOver was not exercised. The available native observations provide pixels and accessibility text, not audio; no microphone permission or substitute Inspector speech action was requested. Exposed identity, Retry, Next, Back, and section labels are accessibility-semantic observations only. Landscape, measured hit targets, focus traversal, keyboard interaction, held/loading behavior, and broader failure variants remain unverified. No held selector or release control was used.

Public Room is Level9 with Residents and Sale neighbors. Synthetic Room is Level1 with declared Kitchen ordering. The [fresh website comparison](website-comparison.md) supports navigation structure and actual safe link behavior, not equal data or an official 503/retry transient. No live failure was induced and no live write occurred.

## Technical Analysis

Problem: Native factory contracts alone did not establish the rendered adjacent-only error, section Retry, or recovered navigation delivery.

Solution: Used the already-installed guarded app for actual CUA taps, accessibility actions, native section navigation, and exact same-namespace cold launch. Retained the original captures and the public read-only comparison. No source changed. Worktree isolation kept this packet outside root's source/registry work, and unslop affected only the written record.
