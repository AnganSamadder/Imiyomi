# Downloaded reference browsing

The cached account screen now searches and opens definitions from one admitted, published generation. It shows the download date and saved coverage, preserves search drafts and subject navigation, and offers Retry Sync without requiring sign-out.

## Boundaries

- Search submits explicitly. Matching, definitions and related-subject lookup use the pinned local reader. The ordinary detail, audio, material and mutation services are not used by this screen.
- Account identity, pending-work admission and authority are checked around asynchronous reads. Foreground validation and the access-expiry timer clear displayed data after refusal. Missing, corrupt, unsupported, expired and unverified downloads have distinct recovery guidance.
- The older 20-row bootstrap preview remains names-only, and appears only when legacy admission explicitly permits it. It cannot replace a revoked or corrupt definition download.
- Retry failure retains the same generation date and query. Successful verified bootstrap returns to the normal app. Incoming search/subject routes preserve their current account and request ownership, including links received during a sync transition. Subject links retain unsent search drafts; incompatible subject types refuse.
- A separate bounded query record preserves the online query's retry/cooldown bytes. Future, corrupt, oversized and unknown query records are preserved rather than overwritten.
- After successful publication, retention keeps the current and preceding known-valid payload. Existing readers retain their in-memory generation. Unknown, corrupt, future and unrelated files are preserved. Deletion failure leaves publication usable and retries cleanup later; this is not an absolute disk bound under I/O failure.
- Images, audio, stroke order, pitch data, personal materials and SRS state are not downloaded. Study submissions, settings and Community actions remain unavailable. Offline practice is not enabled: this generation does not establish assignment/history eligibility for Extra Study.
- Search retains the common 500-result presentation limit and its disclosure. Filtered batching remains a separate search change.

The authority and publication contract is documented in [the S06 foundation](../offline-reference-generation/README.md).

## Verification

Accepted base `08a23f9`, November 7, 2026. Accounts, storage and credentials were synthetic; external transport was denied. These are focused checks, not a broad-suite claim.

| Check | Source and observed result |
| --- | --- |
| Guarded Core run 16 | 42 XCTest tests and 4 Swift Testing methods passed, including storage, retention, sync, admission and fixture-catalog coverage. The OS network-denial probe and positive-execution guard passed. Later Core changes only format the same catch statement. |
| Native run 27 | App candidate `c00a552`: 22 Swift Testing methods passed; reconnect UI passed in 20.194 s and warm-offline UI in 20.061 s. Wrapper exit 0, exact minima 22 unit / 2 UI, transport/result/runtime-warning guards passed. |
| Native fixture run 33 | `25c6cdd`: 5 Swift Testing methods passed, including all 7 authentication selector cases, scripted connectivity, actual-root missing/corrupt/expired/partial/pending-work states and the canonical definition projection contract. Wrapper exit 0, minima 5 unit / 0 UI. |
| Strict run 34 | `142bdbc`: 11 positive methods and both negative boundary methods passed, none skipped. Both result/runtime-warning checks passed; script exit 0. The new root surface actually opened, searched and read its registered local artifact. |
| Cold and dark UI run 22 | `b2157d9`: cold search/detail/Back/failed retry/query and selected-definition relaunch passed in 59.245 s; dark Accessibility XXXL search/missing-assets/Back passed in 45.535 s. That combined run failed its early hot-route assertion and warm button-identifier lookup, so it is not counted as a successful wrapper run. These failures were corrected and independently rechecked. |
| Added-line checks | SwiftLint and adaptive foreground audit passed across 28 changed Swift files. No isolation assertion, test minimum or coverage exclusion was relaxed. |

Regression evidence includes superseded payload retention, restored draft/result ownership, revoked-preview fallback, cold/hot incoming routes, subject-family mismatch, unsent draft loss and stale online intent ownership. Independent safety and integration reviews identified the route defects and reviewed the fixes. The last sync-transition and fixture-contract reviews found no actionable issue.

Strict run 29 failed the existing concrete bootstrapper assertion and rejected two lesson-link summary cards without readings. Ordinary fixture bootstrappers now retain their original type; only the two explicit connectivity scripts use the wrapper. Incomplete summaries remain in their original lesson journeys and are omitted from synthetic definition downloads. Production generation validation remains strict. The canonical projection regression failed before this repair and passed afterward.

## Manual acceptance and reference comparison

The standard Debug app from native run 33 was installed on the owned iPhone 17 Simulator, iOS 26.0.1. In light appearance, cold cached entry showed 19 saved definitions. Typing `Image` produced no result before submission; explicit search, definition, missing-image guidance and Back worked. Failed Retry Sync followed by cached reentry retained `Image`, its result and the original 6:01 AM generation date.

The same definition was inspected while switching the Simulator to dark appearance and Accessibility XXXL. Content wrapped and scrolled through the mnemonic and missing-asset explanation. Simulator appearance/text size were restored to Light/Large and the control session was closed. An earlier same-process warm journey also completed successful synthetic bootstrap → failed Retry Sync → cached definitions.

The public [official One kanji page](https://www.wanikani.com/kanji/%E4%B8%80) was inspected in a separate unauthenticated browser during implementation. Meaning, reading, mnemonic/hint and relation sections informed the native reference hierarchy; remote assets and account controls are explicitly unavailable offline.

![Cached reference coverage in light appearance](reference-light.png)

![Saved image-only definition and missing-image guidance](image-definition-light.png)

![Dark Accessibility XXXL definition header](image-definition-dark-larger.png)

![Scrolled missing-image explanation at Accessibility XXXL](image-assets-dark-larger.png)

## Limits

A manual custom-URL attempt was routed by the Simulator to the separately installed component-contract host. That app was preserved; this is not a manual deep-link pass. Scoped incoming navigation and sync-transition behavior are covered by the native tests. Dynamic appearance switching also left the Simulator's system status text dark; no system-bar or hardware appearance fix is claimed here.

Production `AccountRuntime` access wiring was source-reviewed, but the new app-level factory tests use the hermetic root rather than a live account. There is no executed concurrent cross-instance publication/open test, production network refresh, physical phone, VoiceOver, orientation or performance claim. Remote account changes that have not been observed cannot be detected while disconnected. Final phone delivery is separate from this Simulator evidence.
