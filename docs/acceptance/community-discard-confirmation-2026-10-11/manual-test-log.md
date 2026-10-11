# COMMUNITY-032 confirmation — resumed check and contrast failure

October11 UTC. Committed app source `fe07639785f46d31a3560331c84bd11e6d5026ff`,
protected-main2f6b plus original699 reply-draft evidence and confirmation8c.
Strict build exit0; [complete quiet output](committed-build.log) is empty.
Built/installed Debug dylib SHA-256:
`3c877731c8875d8afcecdbd3d1677597baa9ccca3c16ef4ebb405a9809740849`.
No new automated test result: presentation-only change, existing draft/submission
contracts unchanged. One independent source/spec review clear; manual gates below.

Owned iPhone17/iOS26.0.1/23A8464 portrait, Simulator
67109B9F-D2FE-42FD-83E0-92AAE86306DD. Retained namespace
`community-reply-draft-manual-20261011-0823`; ordinary argv
`-UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario communityLoaded`.
PID93392→99375→99603. Actual argv and three guards UI_TESTING=1,
NETWORK_DENY_ALL=1 and exact run-ID checked separately before every input,
appearance and termination. No token/production dependency/fixture reset.
No Reply submission, Like, Bookmark, Edit or owner mutation.

Initial fresh Simulator binding failed ScreenCaptureKit -3811; existing binding
then supplied actual current pixels/AX. No host/security repair. Actual restored
topic3→post1 Reply reopens destination and exact body:

```text
Synthetic draft for local restoration only.
Second line.
```

| Inventory / UTC | Navigation and controls | Expected / observed | Original screenshot | Result |
| --- | --- | --- | --- | --- |
| COMMUNITY-032 /09:03:52 | Same namespace, installed committed app→restored topic3→actual post1 Reply, Light/Accessibility Medium | Exact multiline draft/destination | simulator/COMMUNITY-032-00-restored-draft-light-axm.png | Scoped reopen |
| COMMUNITY-032 /09:04:31 | Actual Discard Draft | New large sheet dismisses focus/keys; complete local-only/submitted warning and reconciliation warning, both actions visible | simulator/COMMUNITY-032-01-confirmation-light-axm.png | Larger-text content observed |
| COMMUNITY-032 /09:05:05 | Guarded Dark appearance, same sheet | Both complete warnings/actions | simulator/COMMUNITY-032-02-confirmation-dark-axm.png | Larger-text dark observed |
| COMMUNITY-032 /09:30:07 | Human unlocked Mac; Dark/default sheet through Computer Use | Both full warnings/actions | simulator/COMMUNITY-032-03-confirmation-dark-default.png | Layout observed; contrast fails |
| COMMUNITY-032 /09:30:28 | Guarded Light/default appearance | Both full warnings/actions | simulator/COMMUNITY-032-04-confirmation-light-default.png | Layout observed; contrast fails |
| COMMUNITY-032 /09:30:40 | Actual Keep Draft | Composer has exact body and topic3/post1 destination | simulator/COMMUNITY-032-05-keep-preserves-draft.png | Preservation passes |
| COMMUNITY-032 /09:31:00 | Actual Discard Draft→Sheet Grabber exposed secondary Cancel | Confirmation dismisses, exact body/destination retained | simulator/COMMUNITY-032-06-sheet-cancel-preserves-draft.png | Accessibility dismissal passes; not swipe |
| COMMUNITY-032 /09:31:29 | Guarded terminate/relaunch same namespace→restored topic3→actual post1 Reply, PID99375 | Exact body/destination reopen | simulator/COMMUNITY-032-07-relaunch-kept-draft.png | Restoration passes; Done visible/keys absent, not Done interaction |
| COMMUNITY-032 /09:31:59 | Actual Discard→explicit red Discard→settled topic→actual post1 Reply | Empty body, topic3/post1 destination, disabled Reply | simulator/COMMUNITY-032-08-confirmed-discard-empty-reopen.png | Local discard passes |
| COMMUNITY-032 /09:32:27 | Guarded terminate/relaunch same namespace→actual post1 Reply, PID99603 | Empty body/disabled Reply remain | simulator/COMMUNITY-032-09-relaunch-cleared-draft.png | Deletion persistence passes |

After02, guarded default text-size change succeeded but Computer Use reported
the Mac locked and automatic unlock failed. Root asked the human; no bypass/retry.
Human confirmed unlock approximately09:25UTC. Checks03–09 resume that exact state.
Capture times are original-file mtimes converted explicitly to UTC.
After confirmed discard, first transition pixels briefly said destination
unavailable; settled topic/reopen08 is the final state credited.
Only this synthetic local draft was deleted; it can be recreated from the text
above. Final PID99603 is Light/default, reopened empty reply. No Reply tapped.

Independent image-only review inspected all ten originals once: no private data;
four full warnings; populated05–07 and empty08–09 match. Default solid sRGB3×3
glyph/control samples excluding antialias edges establish a contrast failure:

| Action | Light foreground/background / ratio | Dark foreground/background / ratio |
| --- | --- | --- |
| Keep Draft | (0,136,255)/(233,233,235):2.9033:1 | (0,145,255)/(57,57,61):3.5553:1 |
| Discard Draft | white/(255,56,60):3.5697:1 | white/(255,66,69):3.4329:1 |

Light Keep is below even3:1; all four are below conservative4.5:1 normal-label
target. Sample centers: Keep fg(701,993), bg(493,956); Discard fg(494,1197),
bg(459,1161), originals03/04. Glyph pixel height alone does not establish exact
point-size. A bounded styling follow-up is required before visual acceptance.

Fresh public-topic Helium comparison: [comparison.md](comparison.md).
Exact official authenticated composer unavailable without account setup.
Remaining: corrected rendered contrast, actual scrolling/drag/touch-area
measurement, spoken VoiceOver, orientation. Simulator Features menu inspected
09:35 has appearance/text-size/increase-contrast but no VoiceOver control;
Escape changed none. AX labels/roles are observed, not spoken VoiceOver proof.
Historical coordinate input fails before action with noWindowsAvailable; no host
repair/bypass. Whole COMMUNITY-032 partial; no exclusion/whole-ID promotion.

## Technical Analysis

The old popover cut off the reconciliation clause at larger text. The native sheet
shows both paragraphs in all four modes; Keep, accessibility dismissal, restoration
and confirmed local deletion work. Pixel review found low-contrast actions;
correction and fresh manual evidence remain required. No whole-feature acceptance.
