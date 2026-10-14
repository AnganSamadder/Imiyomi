# Manual Community session prerequisite audit

Bounded credential/setup truthfulness is accepted; completed native authentication
is not. COMMUNITY-009/010 remain **partial**, with no approved exclusion.

## Provenance and method

Every row uses owned FF33FE88-60B0-40DE-AAC0-3DF48DC89FDF, iPhone17,
iOS26.0.1/23A8464, portrait402×874pt, ordinary communityLoaded synthetic account.
Community credentials are in-memory fixture data; external transport denies all.
Each of nine process admissions passed five guards in
[capture-metadata.json](simulator/capture-metadata.json). No real credential,
Keychain, owner store, browser authorization or live mutation was used.

01–14: committed fbe996a5/debug7bba5080.15–43: committed0e5a31ca/debug903900e6.
44–47: committed7fa4bfba/debugcf8ac393 after accepted main6706eb9e integration.
Metadata records each exact UTC capture time, commit, PID/namespace, fixture,
appearance, text size, path, bytes and SHA256. All47 native originals are746×1660
whole Simulator-window JPEGs from Computer Use, not automated XCTest images.
Build/install/launch/appearance CLI setup does not count as manual interaction.

Fresh AX indices and exact owned-window guards preceded input. State observation
and screenshots followed taps; dismissing an alert sometimes needed one settling
observation. Back initially failed a literal expectation “Browse discussions”;
fresh pixels/AX proved the actual heading was uppercase “BROWSE DISCUSSIONS”.
One helper retained Light context for Dark21–26; corrected metadata uses explicit
Dark launch/PID60741 admission and dark pixels. The original tool trace is not
rewritten; subsequent calls passed context explicitly.

There are no input fields or keyboard behavior in this bounded screen family.
Headings, buttons, native Back, alert actions and authorization hint were inspected
in AX. This is semantics inspection, not spoken VoiceOver or an automated
accessibility audit. AX target taps reveal offscreen controls. AX-container scroll
was inert; reliable touch scrolling remains blocked-verification by the CUA input
path. No landscape, secure error/retry or production-unavailable-screen manual
pass is claimed. Date/device/fixture/source/accessibility/website fields here and
metadata apply to every row. Each linked original supplies the exact screenshot
path; “Expected / observed” states both the expectation and actual result.

## State-by-state log

| Original / UTC | Inventory state | Exact navigation / controls | Expected / observed | Result / follow-up |
| --- | --- | --- | --- | --- |
| [01](simulator/COMMUNITY-009-stored-light-default-01.jpeg) 2026-10-14T08:29:15Z | COMMUNITY-009.stored | Community → Community Session | Stored credential; authority explicitly unverified; no credential shown | Pass; pale captions sent for repair |
| [02](simulator/COMMUNITY-009-authorization-alert-light-default-02.jpeg) 2026-10-14T08:29:41Z | COMMUNITY-009.auth-confirmation | Tap authorization fixture review | Local-only warning; Record and Cancel visible | Pass |
| [03](simulator/COMMUNITY-009-pending-light-default-03.jpeg) 2026-10-14T08:30:13Z | COMMUNITY-009.pending | Cancel02; reopen review; Record | Cancel restores stored; recording shows local review only | Pass |
| [04](simulator/COMMUNITY-009-repeat-cancel-stored-light-default-04.jpeg) 2026-10-14T08:30:25Z | COMMUNITY-009.cancel-stored | Review Fixture Again → Cancel | Original stored status restored | Pass |
| [05](simulator/COMMUNITY-010-revocation-alert-light-default-05.jpeg) 2026-10-14T08:30:32Z | COMMUNITY-010.revocation-confirmation | Auth Record → Cancel Fixture Review; tap revocation review | No removal/server revocation; both controls | Pass |
| [06](simulator/COMMUNITY-010-revocation-recorded-stored-light-default-06.jpeg) 2026-10-14T08:30:49Z | COMMUNITY-010.revocation-record | Cancel05; reopen; Record | Stored status unchanged | Pass |
| [07](simulator/COMMUNITY-010-signout-alert-light-default-07.jpeg) 2026-10-14T08:30:52Z | COMMUNITY-010.signout-confirmation | Tap local sign-out | Local-removal warning distinguishes other devices | Pass |
| [08](simulator/COMMUNITY-010-signedout-light-default-08.jpeg) 2026-10-14T08:31:01Z | COMMUNITY-010.signedout | Cancel07; reopen sign-out; confirm | Cancel preserves stored; confirm shows signed out | Pass |
| [09](simulator/COMMUNITY-010-cancel-restores-signedout-light-default-09.jpeg) 2026-10-14T08:31:35Z | COMMUNITY-009.cancel-signedout | Auth Cancel; reopen → Record → Cancel Fixture Review | Both paths restore signed out, not stored | Pass |
| [10](simulator/COMMUNITY-010-public-browse-after-signout-light-default-10.jpeg) 2026-10-14T08:32:04Z | COMMUNITY-010.public-browse | Tap Community Back | Public Latest topics remain visible | Pass; actual heading uppercase BROWSE DISCUSSIONS |
| [11](simulator/COMMUNITY-010-reenter-signedout-light-default-11.jpeg) 2026-10-14T08:32:07Z | COMMUNITY-010.back-reentry | Tap Community Session from10 | Signed out survives Back/reentry | Pass; same process |
| [12](simulator/COMMUNITY-009-stored-dark-default-12.jpeg) 2026-10-14T08:33:17Z | COMMUNITY-009.stored | Fresh Dark/default → Community Session | Stored/unverified status | Pass; baseline captions |
| [13](simulator/COMMUNITY-009-authorization-alert-dark-default-13.jpeg) 2026-10-14T08:33:19Z | COMMUNITY-009.auth-confirmation | Tap authorization review | Dark local-only warning/controls | Pass |
| [14](simulator/COMMUNITY-009-pending-dark-default-14.jpeg) 2026-10-14T08:33:23Z | COMMUNITY-009.pending | Record; capture; Cancel Fixture Review | Local-only pending; cancellation restores stored | Pass |
| [15](simulator/COMMUNITY-009-stored-light-default-postfix-15.jpeg) 2026-10-14T08:37:19Z | COMMUNITY-009.stored | Install contrast build; fresh Light/default → Session | Complete stored card; repaired captions | Pass |
| [16](simulator/COMMUNITY-009-authorization-alert-light-default-postfix-16.jpeg) 2026-10-14T08:37:32Z | COMMUNITY-009.auth-confirmation | Tap authorization review | Complete warning and controls | Pass |
| [17](simulator/COMMUNITY-009-pending-light-default-postfix-17.jpeg) 2026-10-14T08:37:34Z | COMMUNITY-009.pending | Record; Review Fixture Again → Cancel after capture | Local-only pending; repeated cancel restores stored | Pass |
| [18](simulator/COMMUNITY-010-revocation-alert-light-default-postfix-18.jpeg) 2026-10-14T08:37:39Z | COMMUNITY-010.revocation-confirmation | Tap revocation review; Record after capture | Warning complete; recording leaves stored | Pass |
| [19](simulator/COMMUNITY-010-signout-alert-light-default-postfix-19.jpeg) 2026-10-14T08:37:44Z | COMMUNITY-010.signout-confirmation | Tap local sign-out | Warning/controls complete | Pass |
| [20](simulator/COMMUNITY-010-signedout-light-default-postfix-20.jpeg) 2026-10-14T08:37:47Z | COMMUNITY-010.signedout | Confirm local sign-out | Signed-out card complete | Pass; in-memory fixture |
| [21](simulator/COMMUNITY-009-stored-dark-default-postfix-21.jpeg) 2026-10-14T08:38:30Z | COMMUNITY-009.stored | Fresh Dark/default → Session | Complete stored card; repaired captions | Pass; corrected trace context below |
| [22](simulator/COMMUNITY-009-authorization-alert-dark-default-postfix-22.jpeg) 2026-10-14T08:38:34Z | COMMUNITY-009.auth-confirmation | Tap authorization review | Dark warning/controls complete | Pass |
| [23](simulator/COMMUNITY-009-pending-dark-default-postfix-23.jpeg) 2026-10-14T08:38:38Z | COMMUNITY-009.pending | Record; Cancel Fixture Review after capture | Pending local-only; cancel restores stored | Pass |
| [24](simulator/COMMUNITY-010-revocation-alert-dark-default-postfix-24.jpeg) 2026-10-14T08:38:45Z | COMMUNITY-010.revocation-confirmation | Tap revocation review; Cancel after capture | No removal/request; stored restored | Pass |
| [25](simulator/COMMUNITY-010-signout-alert-dark-default-postfix-25.jpeg) 2026-10-14T08:38:51Z | COMMUNITY-010.signout-confirmation | Tap local sign-out | Dark warning/controls complete | Pass |
| [26](simulator/COMMUNITY-010-signedout-dark-default-postfix-26.jpeg) 2026-10-14T08:38:55Z | COMMUNITY-010.signedout | Confirm local sign-out | Dark signed-out card complete | Pass |
| [27](simulator/COMMUNITY-009-top-light-axmedium-postfix-27.jpeg) 2026-10-14T08:40:08Z | COMMUNITY-009.introduction | Fresh Light/AX Medium → Session | Title/privacy text wraps | Pass for top; no stored-card proof |
| [28](simulator/COMMUNITY-009-stored-light-axmedium-postfix-28.jpeg) 2026-10-14T08:41:05Z | COMMUNITY-009.stored-partial | AX-container scroll down1 inert; click stored heading | Heading revealed; body below viewport | Partial; touch-scroll blocked |
| [29](simulator/COMMUNITY-009-authorization-alert-light-axmedium-postfix-29.jpeg) 2026-10-14T08:41:31Z | COMMUNITY-009.auth-confirmation | Tap authorization review | Large warning and both controls fit | Pass |
| [30](simulator/COMMUNITY-009-pending-light-axmedium-postfix-30.jpeg) 2026-10-14T08:41:49Z | COMMUNITY-009.pending | Record; Cancel Fixture Review after capture | Pending card/destination/controls complete | Pass |
| [31](simulator/COMMUNITY-010-revocation-alert-light-axmedium-postfix-31.jpeg) 2026-10-14T08:41:52Z | COMMUNITY-010.revocation-confirmation | Tap revocation review; Cancel after capture | Large local-only warning complete | Pass |
| [32](simulator/COMMUNITY-010-signout-alert-light-axmedium-postfix-32.jpeg) 2026-10-14T08:41:56Z | COMMUNITY-010.signout-confirmation | Tap local sign-out | Large local-removal warning complete | Pass |
| [33](simulator/COMMUNITY-010-signedout-light-axmedium-postfix-33.jpeg) 2026-10-14T08:41:58Z | COMMUNITY-010.signedout | Confirm local sign-out | Full signed-out card; next card continues | Pass for status card |
| [34](simulator/COMMUNITY-009-top-dark-axmedium-postfix-34.jpeg) 2026-10-14T08:42:48Z | COMMUNITY-009.introduction | Fresh Dark/AX Medium → Session | Large title/privacy explanation | Pass for top; no stored-card proof |
| [35](simulator/COMMUNITY-009-authorization-alert-dark-axmedium-postfix-35.jpeg) 2026-10-14T08:42:50Z | COMMUNITY-009.auth-confirmation | Tap authorization review | Dark large warning/controls fit | Pass |
| [36](simulator/COMMUNITY-009-pending-dark-axmedium-postfix-36.jpeg) 2026-10-14T08:42:52Z | COMMUNITY-009.pending | Record; Cancel Fixture Review after capture | Complete pending card/controls | Pass |
| [37](simulator/COMMUNITY-010-revocation-alert-dark-axmedium-postfix-37.jpeg) 2026-10-14T08:42:56Z | COMMUNITY-010.revocation-confirmation | Tap revocation review; Cancel after capture | Dark large local-only warning complete | Pass |
| [38](simulator/COMMUNITY-010-signout-alert-dark-axmedium-postfix-38.jpeg) 2026-10-14T08:43:01Z | COMMUNITY-010.signout-confirmation | Tap local sign-out | Dark large local-removal warning complete | Pass |
| [39](simulator/COMMUNITY-010-signedout-dark-axmedium-postfix-39.jpeg) 2026-10-14T08:43:04Z | COMMUNITY-010.signedout-partial | Confirm local sign-out | Signed-out body; URL below viewport | Partial viewport; not full-card pass |
| [40](simulator/COMMUNITY-010-signedout-destination-dark-axmedium-postfix-40.jpeg) 2026-10-14T08:46:27Z | COMMUNITY-010.signedout | Click actual noninteractive destination AX text | Full signed-out card/URL revealed | Pass by AX reveal; not touch scroll |
| [41](simulator/COMMUNITY-010-cold-reseed-dark-axmedium-postfix-41.jpeg) 2026-10-14T08:47:20Z | COMMUNITY-010.cold-reseed | Terminate signed-out app; same-namespace cold launch → Session | Scenario re-seeds stored credential | Observed limitation; no cold-persistence pass |
| [42](simulator/COMMUNITY-009-stored-complete-dark-axmedium-postfix-42.jpeg) 2026-10-14T08:47:23Z | COMMUNITY-009.stored | From41 click actual stored explanation AX text | Full Dark large stored/unverified card/URL | Pass by AX reveal |
| [43](simulator/COMMUNITY-009-stored-complete-light-axmedium-postfix-43.jpeg) 2026-10-14T08:48:22Z | COMMUNITY-009.stored | Cold Light/AXM → Session; click stored explanation | Full Light large stored card/URL | Pass by AX reveal |

### Main-integrated spot check

| Original / UTC | Inventory state | Exact navigation / controls | Expected / observed | Result / follow-up |
| --- | --- | --- | --- | --- |
| [44](simulator/COMMUNITY-009-integrated-stored-light-default-44.jpeg) 2026-10-14T09:05:46Z | COMMUNITY-009.stored | Install native05 main-integrated build; fresh Light/default → Session | Stored/unverified card and repaired captions | Pass |
| [45](simulator/COMMUNITY-009-integrated-authorization-light-default-45.jpeg) 2026-10-14T09:05:48Z | COMMUNITY-009.auth-confirmation | Tap authorization review; Cancel after capture | Local-only alert; cancel restores stored | Pass |
| [46](simulator/COMMUNITY-010-integrated-cancel-light-default-46.jpeg) 2026-10-14T09:05:57Z | COMMUNITY-010.cancel-stored | Revocation review → Cancel; local sign-out → Cancel | Both restore stored without removal | Pass |
| [47](simulator/COMMUNITY-010-integrated-dismiss-light-default-47.jpeg) 2026-10-14T09:06:47Z | COMMUNITY-010.dismiss | Tap Community Back; then Done; inspect settled root | Public list then Today; presented sheet removed | Pass; no root account sign-out |

## Website comparison and remaining gaps

Helium Incognito opened community.wanikani.com/login at07:12UTC and rendered
www.wanikani.com/login. After implementation the same official destination was
refreshed/reobserved at08:44UTC. Both references are pinned in metadata and
[observation.md](website/observation.md). Empty fields with official placeholders,
unchecked persistence, login-required alert, Login and recovery links were seen.
No input, toggle, login, recovery or account action occurred.

The website offers authentication; this prerequisite does not. Native status
cards preserve the distinction between public browsing, stored local credentials
and authorization. Local fixture-review dialogs and adaptive card hierarchy are
truthful iOS adaptations, not equivalent completed sign-in/revocation flows.
Callback/key-scope setup, verified session/permission state, production setup UI,
secure error/retry manual coverage and cold session persistence remain incomplete
or unverified. Live mutation-dependent behavior was intentionally not performed;
it is not live-verified.41 explicitly proves same-namespace scenario re-seeding
on cold launch, not production secure-store or fixture session persistence.

## Focused checks and independent review

Native03:6 selected methods PASS, zero failures/skips/expected failures; complete
log/summary/tree preserved. Earlier missing-helper compile failure01 and valid
Review-drain trap02 are preserved, not converted into passes. Two actual host VM
methods also passed under OS denial; overlapping executions are not added as
unique tests. Native04: incremental paint-only build exit0, full three-line log
read. No static-label tests or full-suite rerun were added.

Independent review inspected baseline01–11/public login, then17 new originals
15,20,21,26–39. It found the pale captions; the local repair changed approximate
Light JPEG samples3.36/3.03:1 to21.00/18.73, Dark14.92/13.37. Large dialogs29/35,
31/37,32/38 show full titles, explanations, primary actions and Cancel. No new
internal card/dialog clipping or misleading wording was found. These samples
are not lossless or whole-screen WCAG certification. Root inspected40/42/43
complete target-revealed cards; originals28/39 remain partial and unchanged.
Source/root review and automated checks are distinct from rendered manual proof.

Native05 main-integration result reports the same6 selected methods PASS, zero
failures/skips/expected failures, exit0. Complete217-line log, summary and tree
were read; inherited redundant-require/unused-result/Sendable warnings remain,
with no unrelated cleanup. The Community view, ViewModel and AppContainer source
have no diff from0e5a31ca, so appearance evidence is reused rather than repeated.
44–47 manually spot-check this exact integrated binary. A fresh independent
correctness/evidence review found no new source defect, but caught swapped log
rows40–43 caused by alphabetic instead of numeric ordering. Their mappings and
metadata order were corrected; original pixels, UTC timestamps and pins remain
unchanged. This is a recorded evidence correction, not a new product fix.

## Technical Analysis

- Problem: stored credential presence implied authority; local intent review
  looked like real authorization/revocation, and two captions were too pale.
- Solution: honest stored/setup states, explicit local confirmations, cancellation
  restoration and separate local removal; adaptive primary text for the two
  explanations. Genuine authentication remains required work.
