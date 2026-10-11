# Restored category — passing-after manual boundary

Requirements: COMMUNITY-006/033/037, visible category restoration only. Whole IDs
remain partial. Product commit `094f45b8`, iPhone17/iOS26.0.1/23A8464,
owned device `67109B9F-D2FE-42FD-83E0-92AAE86306DD`.
Compiled and installed WaniKani.debug.dylib SHA256:
`4f021fab48345b7c9fe9e08602265bae97ba0651f39ed93f9f0513e631b7db77`.
Actual installed bundle AD98E2EC matched that hash.

Same preserved synthetic namespace `community040-20261011-static-manual-01`;
communityLoaded/static overlay. Before each interaction/reconstruction, argv and
UI_TESTING=1, NETWORK_DENY_ALL=1 and exact run ID were checked. PIDs81257→81685→82492.
An initial support launch used incorrect Authenticated/FixtureScenario flag names
and exited before interaction. It is not a manual pass. Correct existing admission
flags FixtureAccountAuthenticated/FixtureAccountScenario launched successfully.
No store reset/reseed, production credential/client or live submission was used.

Actual Computer Use taps and subsequent rendered AX/pixel inspection below;
simctl only installed/launched/configured appearance/text and exported captures.
This is not XCUITest. Times are UTC file capture times. Filenames below are within
simulator/, with `.png` suffix. Portrait throughout this new bounded check.

| IDs / time | Navigation and controls; expected | Observed / screenshot |
| --- | --- | --- |
| 006/037,12:32:09 | Launch retained saved1003/Top Replies; inspect category, filter, posts and concealment. | Japanese Language visible in pixels/AX; one940402 post, spoiler concealed. `COMMUNITY-037-05-final-restored-top-category-light-default`. Pass. |
| 006/033/037,12:32:25 | Tap Show All Posts; retain topic/category and load both posts. | Two posts, Japanese Language retained, all four spoilers concealed. `COMMUNITY-037-06-final-all-category-light-default`. Pass. |
| 033/037,12:32:41 | Dark/default; tap Show Top Replies. | One server-ranked post; category visible, header legible. `COMMUNITY-037-07-final-top-category-dark-default`. Pass. |
| 033/037,12:33:10 | Dark/Accessibility Medium; tap Show All Posts. | Two posts/category in AX; large control and content wrap. Indexed tap scrolls to control, category above viewport. `COMMUNITY-037-08-final-all-controls-dark-accessibility-medium`. Control pass, not category pixel proof. |
| 006/037,12:33:27 | Guarded same-namespace terminate/relaunch; inspect all-post saved leaf in Dark/Accessibility Medium. | Two posts/category/concealment retained; header and category fit. `COMMUNITY-037-09-final-all-relaunch-category-dark-accessibility-medium`. Pass. |
| 037,12:33:36 | Switch Light, same Accessibility Medium state; inspect header. | Category fits and wraps without observed truncation. `COMMUNITY-037-10-final-all-category-light-accessibility-medium`. Pass. |
| 033/037,12:33:52 | Tap Show Top Replies at Light/Accessibility Medium. | One ranked post, category retained in pixels/AX. `COMMUNITY-037-11-final-top-category-light-accessibility-medium`. Pass. |
| 033,12:34:30 | Default text; Show All Posts; Reveal outer spoiler8; expand inner resources; tap observed safe9001 link at354,1580. | Native9001 detail opens, five of six posts; no browser. `COMMUNITY-033-12-final-safe-native-link-light-default`. Pass. Destination has no category fixture; not a category assertion. |
| 033/037,12:34:46 | Tap observed native Back at105,365. | Original1003/all/two posts/category restored; spoilers concealed. `COMMUNITY-033-13-final-back-category-light-default`. Pass. |
| 033/037,12:35:30 | Tap Done at614,365; Settings tab596,1538; fresh Community button. | Sheet dismisses to Today, Settings opens, Community reopens saved1003/all/category and concealed posts. `COMMUNITY-033-14-final-done-reopen-category-light-default`. Pass. |
| 006/037,12:35:45 | Guarded same-namespace terminate/relaunch, Light/default. | Saved1003/all/two posts/category and concealed spoilers restored. `COMMUNITY-037-15-final-all-relaunch-category-light-default`. Pass. |

Accessibility: category text, filter labels/help, post counts and concealed/revealed
state appeared in the rendered native tree. Back/Done and safe link actions did
not appear as individual buttons in this provider; actual visible coordinate taps
worked. Spoken VoiceOver remains blocked by the unavailable Simulator control,
documented in the sibling spoiler packet. These AX observations are not speech proof.
At large text the lower date rows extend below the viewport normally; no full-scroll
or all-control-family certification is claimed. Pointer scroll at400,750/up3 caused
no offset, retained as unverified. Indexed controls did scroll and execute.

## Sequential official comparison after the fix

Actual read-only Helium incognito public76043, approximately12:36 UTC, same official
URL and account prerequisites in README. Sticky title retains Japanese Language
and Book Clubs links; no category/account/write action. Compared immediately after
native1003 captures: native category is present before/after process reconstruction,
filter changes, safe-link Back and sheet reentry, matching persistent category context.
Website groups nested categories below its sticky title; native uses a flat catalog
label alongside discussion metadata below its hero. This is a documented native
adaptation for this single-category fixture, not full hierarchical/action parity.
Desktop Light only; no deployed transient/mobile/Dark category claim. Capture omitted
because documented Helium export is unavailable and public results include voter
avatars; dated observations preserve structure without storing identities.

## Focused automated and source evidence

Metadata-first RED05: one method fails empty/idle/two reads, zero pass/skip;
12:22:16.341→12:23:17.748UTC, exit65. GREEN06:18 methods pass, zero fail/skip;
12:29:19.602→12:30:40.683UTC, exit0. Seven category lifecycle/Retry methods,
seven spoiler parser methods, three overlay admission/read-scope methods and the
actual strict root factory isolation method. Full output/summary/tree preserved
under automated/metadata-first-*. Root read the complete outputs. No XCUITest or
clean/full-suite claim. ONE initial-hub-source-review.md is scoped clear; it does
not replace this manual evidence. Both prior manual-failing candidates remain intact.

Result: this category-restoration boundary passes the listed manual checks.
Whole COMMUNITY-006/033/037 remain partial: full categories/hierarchy/actions,
transient/manual recovery matrix, direct scrolling and spoken accessibility are
not certified. No exclusion, owner mutation or private account capture.

## Technical Analysis

- Problem: hub startup superseded the metadata-first visible-topic catalog read;
  cancellation then left category state idle. Earlier green seams missed this order.
- Solution: ordinary startup joins active catalog publication; explicit Retry keeps
  supersession. The new failing-before seam and same-store native reconstruction
  establish the bounded passing-after result.
