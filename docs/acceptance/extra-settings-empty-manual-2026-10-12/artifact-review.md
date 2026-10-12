# Empty Extra Study / Settings / Auth packet review

**Scoped clear; no concrete blocker to retaining this partial manual packet.** No whole-ID or full-parity acceptance. Reviewed once, source/evidence only: worker HEAD `fd69d06b29b9674624c0e0c95c8c86ded77f014d`, packet `docs/acceptance/extra-settings-empty-manual-2026-10-12`, product `1a3ce7711c54f84c56207ef313a037d419f6b779`, recorded debug `cf734b283de2f37f162e717f6d38b226ce866ccdf7c11f236909321cb1765b17`. Evidence-base41a99→fd69 changes only22 packet files:18 PNGs and4 documents.

## Checks and supported claims

Read README, complete manual log, website comparison and full manifest. Independently recomputed all18 PNG SHA-256 hashes/file sizes and decoded dimensions:18/18 match, all1206×2622, sequence0–17, no missing/unlisted PNG. Manifest timestamps are ordered; first-zero05:16:24Z→warm-stale05:23:16Z is exactly412seconds. Did not independently certify tap/load timestamps or file creation timestamps. Inspected all18 actual original images once, without editing/exporting them.

- **EXTRA-005 / EXTRA-011:** all three disabled zero cards and the read-only note visibly fit default Light/Dark samples. Enlarged top initially leaves lower content below viewport; lower and all-card AX-reached samples then actually expose descriptions/counts/note above tab chrome. Recorded coordinate taps on each default visible disabled card leave the selector unchanged. Native entry/Back and cold navigation are supported by the exact action log, not inferred from still images.
- **SETTINGS-011:** title/privacy message/Continue fit all four captured appearance/text combinations. The popover has no visible Cancel button. Actual cancellation uses the exposed dismiss-region secondary action, exercised Dark/default and post-cold Light/default; the four appearance captures are not four independent cancellation actions. One guarded Continue dismisses back to Settings with no observed browser/error, and reopening/cold return still requires confirmation. This supports fixture-only native boundary behavior, not a real OS handoff or runtime audit-event count.
- **AUTH-012, narrowly:** same-namespace55853→61089 reconstructs Today0/0 and manually reentered three-zero Extra Study/no saved session; cold confirmation/cancellation leaves Settings. This is declared no-work fixture reconstruction, not onboarding/token authentication, account byte preservation or navigation/dialog-stack restoration.

## Relevant source and safety trace

At exact1a3, `ExtraStudyViewModel.swift:315` sets300-second maximum freshness. Lines1034–1062 require a deadline, cap it by source validity and schedule refresh-required on expiry. Lines822–841 forbid zero-count starts and represent stale Recent Mistakes as unavailable;911–914 establish freshness after the current load publishes. `ExtraStudyView.swift:148–151` loads only idle state, while376–382 exposes explicit Refresh when required. Warm loaded appearance alone does not reload; foreground refresh is a separate169–182 lifecycle path. The412-second observation is consistent with intended expiry, **not instrumented proof of its exact runtime cause/deadline**. Cold fresh zeros do not prove manual Refresh recovery. Image13 honestly shows unavailable count plus Refresh, not unchanged warm zero.

`SecureExternalHandoff.swift:49–81` resolves the exact allowlisted HTTPS app-settings URL, excluding credentials/port. Its243–254 native confirmation includes Continue and a cancel-role action;276–296 checks policy before `openURL`, then updates completion on MainActor. `NativeRootView.swift:74–87` replaces OpenURL only when fixture isolation/disposition exists, records a local denied handoff and returns handled unless the separately selected discarded diagnostic applies. The packet's ordinary newUser argv includes no handoff diagnostic. These source boundaries support the reported guarded fixture behavior; they cannot make still images prove event counts, live credential safety or production browser success. No broad unchanged-source audit or new execution performed.

## Material limits remain open

One wheel and one drag did not move the viewport; actual AX reach is visible layout evidence, not ordinary touch-scroll success or VoiceOver. No spoken VO, target measurement, numeric contrast pass, landscape/other-device proof. Disabled card text is intentionally muted; the full enabled read-only note remains visible. No private App Settings visit, live empty account, OS browser handoff, preference mutation/persistence, token entry/clearing, Sign Out, active practice or offline/error retry. Manual Refresh and immediate fresh warm reentry are unverified. The public guide's documented mode concepts/order are a recorded fresh read-only comparison, not an observed live empty-account state or native security proof.

Verdict: retain the source-pinned packet as **partial evidence for EXTRA-005/011, SETTINGS-011 and the declared-empty portion of AUTH-012**. Do not promote a whole requirement or replace any stated blocked/unverified boundary. No corrective product change or extra test campaign is requested by this review.

## Technical Analysis

**Problem:** Static four-mode screenshots and elapsed warm reentry could overstate cancellation, gesture access, authentication or freshness recovery.

**Solution:** No implementation change. Original validation, source trace and exact action log support the narrow claims while preserving the unverified boundaries. Used code-review, change-safety and SwiftUI skills. Worker wrote only this ignored report; no source/registry/evidence edits, builds/tests, UI/Simulator/browser/network/PR action or store inspection. Existing review tree and all old artifacts remain untouched.
