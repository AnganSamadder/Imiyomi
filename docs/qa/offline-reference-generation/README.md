# Published offline reference generation

This S06 foundation stores searchable definitions in a separate immutable artifact. It does not expand the cached screen or enable offline study. S07 owns that interface and any eligible local practice.

## Data and authority contract

- Version 1 stores public subject text, meanings, readings, mnemonics, sentences and subject relations. Hidden subjects and subjects above the observed level grant are excluded. It contains no assignment stages, personal materials, review history, Community data or profile fields. Image/audio/document URLs are removed because this version downloads no assets.
- Each generation has a unique ID, byte count, SHA-256 digest, credential-scope digest, user-identity digest, source start/completion dates and downloaded/source subject counts. These counts describe that API traversal, not complete account history or all WaniKani content.
- Live SwiftData sync remains incremental. The first full sync can reuse its complete API result; later publications fetch a separate full reference traversal without writing those pages into SwiftData. Projection, encoding, decoding and matching stay on background actors. The existing bootstrap display remains bounded to 20 rows.
- Publication follows user/access and full reset-history observations, content sync and matching postflight authority observations. The pointer changes only after checked artifact writes. Ordinary failed refreshes retain the preceding completed artifact and its original date. An interrupted check refuses access until verified recovery.
- An independent pre-armed marker, epoch record and revocation tombstones prevent an older authority pointer from restoring known revoked access. Observed identity, level/grant reduction, earlier expiry or changed confirmed resets revoke older readers. Subscription expiry and backward clocks also refuse. A later successful online traversal can publish a new epoch.
- Reference open checks pending review, study-material and Community evidence before decoding and again before returning. Account replacement and failed cleanup invalidate ownership. No journal is repaired or removed to admit reference access.
- Existing v2 bootstrap data remains a display-only preview. It is never promoted into a definition generation. Its first ordinary offline authority-read failure may preserve the old preview before any new authority evidence. New observations, interrupted/corrupt/unsupported metadata, replacement or cleanup close that migration permit.

## Recovery and limits

Missing, corrupt, unsupported or mismatched generations refuse precisely. Unreadable metadata is preserved. Future authority versions refuse without rewriting their record. New-format pointer rollback cannot override the independent epoch. A binary predating these guards does not honor them; arbitrary old-binary downgrade is unsupported.

Reset confirmation is an invalidation signal, not a server processing-complete receipt. Pre/postflight observations are not a server transaction. The app cannot detect an unobserved reset, refund or account change while disconnected. Current reference data makes no SRS or local-practice eligibility claim.

At this foundation checkpoint, payload retention and the expanded search/detail/reconnect interface remained S07 work. The [downloaded reference follow-up](../offline-reference-browser/README.md) records that implementation and its separate verification. No phone, broad-suite, performance, VoiceOver or orientation claim is made by this foundation.

## Verification

Accepted base `d67cd1a`, final app candidate `6c8b0bc`, November 7, 2026. All accounts and storage were synthetic and external transport was denied.

- Guarded Core run 32 at `f5a37cf`: 44 XCTest tests and 3 Swift Testing tests passed. The mandatory OS sandbox network-denial probe and positive execution guard passed. The later app-only ownership-error fix does not change Core source.
- Final native run `S06B-candidate-37` at `6c8b0bc`: 15 XCTest tests and 21 Swift Testing methods passed, plus the current cached-recovery UI journey in dark appearance at Accessibility XXXL. `Scripts/test.sh` exited 0 with exact minima 36 unit / 1 UI, result validation, denied-transport checks and runtime-warning rejection. Selection covered OfflineReferenceStoreTests, CachedAccountStateTests, AccountSessionCleanupTests and five affected AccountLessonBootstrapTests methods.
- Added-line SwiftLint and adaptive foreground checks passed across 22 Swift files. The unit entry-point shell regression checks passed. New Core files are explicitly classified in Package.swift; audited reset-read tests run in the guarded Core lane rather than the hermetic app lane. No isolation guard or minimum was weakened.
- Independent safety and integration reviews identified earlier-expiry, cleanup-order and legacy-migration defects. Each has a failing regression and a passing final check. The final ownership-error delta was reviewed separately.

Failing-before evidence includes corrupt-authority cleanup and old-pointer restoration, backward publication clocks, compatible user-save failure, full catalog persistence during reference refresh, earlier expiry, first offline legacy admission, and a throwing account-owner cleanup hook. Initial native compilation found a missing new-state switch case; it is corrected. Native run 33 passed the recovery UI but failed the held-load test's exact retired-owner error assertion. That assertion remains intact, and the corrected final run passes it. These earlier runs are not counted as successful suites.

## Manual acceptance

On the owned iPhone 17 Simulator in light appearance, cached entry opened the existing saved preview. Retry Sync returned to recovery after the synthetic offline failure, and entering the same preview again worked. The device-control session was closed. The automated UI journey separately exercised dark larger text and sign-out confirmation on its own synthetic account.

![Existing cached preview in light appearance](cached-preview-light.png)

![Retry retains the cached preview option](cached-retry-light.png)

These screens show the existing fixture-driven preview and recovery flow. Storage and ownership claims come from actual-store, sync and account-runtime tests with injected transport. A production network refresh was not run. New-generation search/detail UI, production cold-launch end-to-end composition, remote account changes while disconnected, VoiceOver, orientation and physical-device behavior remain unproved here. No broad-suite or phone-installation claim is made.
