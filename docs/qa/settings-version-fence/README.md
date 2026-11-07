# Preserve unreadable study settings

A full study-settings save previously replaced the authoritative payload without checking whether this app could read it. An older writer could therefore erase a newer format, malformed evidence or an invalid enum value, then update legacy preference mirrors as if the save had succeeded.

Full saves now decode and validate the current payload inside the storage mutation transaction. Refusal leaves its exact bytes and legacy mirrors unchanged. The production file store's existing lock covers validation and replacement together; verified atomic replacement and rollback remain in use. Missing payloads still upgrade from legacy preferences, and supported v1 snapshots remain writable. The notification-only mutation retains its existing validation.

No format, preference field, UI control or reminder timing changes in this slice. It provides a guarded rollback target for a later settings-format change. Builds before this fix lack the full-save fence. Same-version unknown fields keep the existing decoder behavior, so required new semantics must use a new format version. The file lock coordinates cooperating writers within this process, not separate processes.

## Verification

Base `6f0156f`, implementation `2ad0713`, November 7, 2026. Accounts, stores and transport were isolated from the owner's live account.

- Before the fix, one regression failed with 12 assertions. Full saves overwrote future-version, malformed and invalid-order bytes and changed both checked legacy mirrors.
- The guarded Core run passed all 29 `PreferencesManagerTests` XCTest methods. It covers refusal, valid/missing-payload saves, readback failure rollback, notification-only mutation and shared-file transaction serialization. The OS network-denial probe and execution guard passed.
- A focused native component run passed the actual file-promotion test on the owned iPhone 17 Simulator in 0.037 seconds. It rejects both a full save and notification-only update after another writer promotes the file to version 2, preserving exact bytes. Minimum 1 unit / 0 UI; wrapper, transport/result and runtime checks passed. This test joins the default component selection, increasing its declared minimum from 37 to 38. The full 38-method selection was not rerun here.
- Standard fixture verification passed two Settings retry/revert methods and `testFailedAudioSaveRemainsRecoverableAfterBack_light` in 53.454 seconds. Minimum 2 unit / 1 UI and all wrapper checks passed. These exercise the existing persistence-error presentation, not an injected production future-format file.
- Wrapper entry-point regressions passed with the new selector/count assertion. Added-line SwiftLint and adaptive foreground checks passed across both changed Swift files. Two independent actual-diff reviews found no actionable defect.

Manual denied-transport QA on the same Simulator changed review audio autoplay from off to an unsaved on value after a synthetic storage failure. The error and disabled controls survived Back/reopening. Retry cleared the failure and enabled controls. The value returned to off before device control closed. This checks the existing recovery journey; exact future-format preservation is covered by the real file tests above.

No changed UI needs a new appearance matrix. This receipt does not establish a broad suite pass, cross-process file coordination, physical-device behavior or phone installation. Configurable reminders and their migration policy remain separate work.
