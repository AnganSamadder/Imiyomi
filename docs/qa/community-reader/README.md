# Read-only Community and forum handoff

Accepted base `00db25a`, app source `1c66da4`, final test source `1df3365`. Verified November 7, 2026 with synthetic accounts, isolated storage and denied external transport.

## Behavior

The public reader explains that participation happens on the official website. The hub, loaded topic and unavailable production session share a read-only notice. Each notice uses the existing confirmed handoff and explicitly identifies the forum home page, `https://community.wanikani.com/`.

Unavailable native authorization and authoring controls are hidden. Public topic and numbered-post copy/share controls remain available. Stored Community credentials do not grant production write access. Drafts, pending attempts, local credential removal and recovery retain their existing behavior. Local authorization review and authoring fixtures remain explicitly test-only. Native authorization remains gated by the [existing authority contract blocker](../../acceptance/community-session-contract-blocker-2026-10-06/README.md).

## Executed checks

- NativeContracts `production-contracts-07` at `30c1284`: five XCTest methods passed, zero failures or skips, wrapper exit 0 with minima 5/0. Two new tests exercise the actual production factory and read-only repository through a fresh protocol-backed actor, including permissive server flags, a stored unverified credential, 503 recovery and retained draft/pending-attempt data. Three existing factory/repository contracts also passed. These actor tests make no HTTP/header claim.
- Guarded Core `core-read-client-06`: six existing `DiscourseClientContractTests` passed, wrapper exit 0 and mandatory OS network-denial probe returned errno 1. They check GET-only construction, the unauthenticated category route, public search scopes, topic metadata, rejected external continuation and category metadata. Core source is unchanged.
- Ordinary native `reader-candidate-08` at `30c1284`: 13 XCTest and two Swift Testing neighbor methods passed. They cover handoff policy, unavailable session boundaries, signed-out topic access, cancelled link presentation, reader errors, category recovery, replaced-query errors and rate-limit retries. Its light UI attempt failed, so this run was not an overall wrapper pass.
- UI-only `reader-candidate-10` at `1df3365`: both `CommunityReaderUITests` passed, zero failures or skips, wrapper exit 0 with minima 0/2. Dark Accessibility M took 30.161 seconds; light cancellation/declined-open/retry/public-link availability took 36.304 seconds. Topic progress remains unchanged after cancellation and refusal. Result, transport and runtime-warning guards remain intact.
- StrictFixtureAudit `strict-build-09` built the Integration test target successfully, including the new helper. This is compilation evidence, not an executed test pass. NativeContracts default selection/minimum increased from 35 to 37; entrypoint shell regressions passed. Added-line SwiftLint and adaptive-foreground checks passed.

The valid UI RED at `3027ba0`, using the old app, failed on the missing reader notice. Later failed attempts remain distinct from passes. One native attempt correctly hit the process network guard; the tests were moved to the protocol actor instead of weakening denial. Two compile failures started zero tests. The first light UI attempt tapped a clipped button center despite XCTest reporting it hittable; the final helper requires its tap point below the navigation bar.

Independent safety and integration diff reviews found and resolved missing Integration helper membership and an overbroad authoring condition that hid public links. Final reviewed production source retains the public controls and signed-out authority.

## Manual and website acceptance

On the owned 402-point iPhone 17 Simulator, light appearance shows the read-only notice, website-only participation explanation and no New Topic control. Opening a topic, cancelling confirmation, declining the local opener, retrying and cancelling preserves the same topic and `2 shown of 25 posts`. Topic Back returns to the reader.

![Public reader in light appearance](hub-light.png)
![Topic notice and participation limits](topic-light.png)
![Declined handoff retains the topic](decline-light.png)

Numbered posts retain Copy Post Link and Share Post, with website explanations replacing native Like/Bookmark/Edit controls. Both public link controls were tapped. Share reports that system sharing is disabled in isolated fixture mode. No system sharing or clipboard delivery is certified by these fixture taps.

![Public post link controls](post-actions-light.png)

Dark Accessibility M wraps the notice and destination explanation and exposes a readable confirmation with Cancel. Manual search produced an explicit no-results state, then a populated result after a replacement submission. Categories also loaded. Server-error and retry behavior was exercised by the native production-composition and neighbor tests above.

![Topic notice in dark larger text](topic-dark-large.png)
![Handoff confirmation in dark larger text](confirmation-dark-large.png)

The rendered public [official forum](https://community.wanikani.com/) showed Categories, Latest, Top, Search and a separate Log In action. No authentication, grant or write was attempted. Native navigation remains a deliberate adaptation.

The named signed-out UI fixture still uses fixture-only session composition. Manual screenshots therefore certify the common reader and handoff presentation, not an ordinary production session screen. Production factory/model tests establish unavailable authorization and signed-out write authority; the production-only session view branch was source-reviewed. Held native account-root replacement, actual browser return, VoiceOver, orientation, physical performance and phone installation are not certified here.
