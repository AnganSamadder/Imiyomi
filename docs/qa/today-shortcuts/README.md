# Today shortcut removal acceptance

The Subjects / Extra Study navigation card is removed from Today. Header Search,
the configurable Extra Study widget, and subject access through Progress and
Settings remain available. No saved-layout or session data changes.

## Verification

Eight distinct UI tests passed on an isolated iPhone 17 Simulator running iOS 27.2:

| Journey | Cases | Result |
| --- | ---: | --- |
| Header Search and Settings catalog, retained review draft and custom layout | Light, dark, Accessibility XXXL | 3 passed |
| Extra Study redo-lessons related navigation and restored position via Settings | Standard text | 1 passed |
| Default Today widget starts and resumes the same practice session; duplicate links absent | Light | 1 passed |
| Progress type disclosures, SRS ordering, subject detail and Back | Light; dark with larger text | 2 passed |
| Independent forecast/priority choices and custom layout survive relaunch | Dark | 1 passed |

Runs used `Scripts/test-appearance.sh` with exact test selectors, zero minimum
unit tests, and explicit positive UI minima. Passing cases were retained across
focused runs; this is not a full-suite result. The final Progress and forecast
reruns passed the complete wrapper, including result-count, transport, and
runtime-warning checks. Canonical project generation was restored afterward.

Initial failures exposed an incorrect test assumption about immediate appearance
of the saved-session card, a test tap after collapsing the Radicals grid, and
native menu identifiers missing on iOS 27. The tests now reopen the ordinary
practice button, reveal Vocabulary before tapping it, and identify the four
forecast options by their visible titles and section order when identifiers are
absent. Session, ordering, selection, and relaunch assertions remain in place.

The tested production change is based on `05356753`; the DashboardHomeView blob
is `cf88e61fccc1274dea5c4f550905252318594b9d` in every passing candidate run.

## Manual checks and captures

With synthetic fixture accounts on the isolated Simulator, checked the default
Today layout in light and dark, opened and dismissed header Search, and scrolled
to Extra Study in dark. Recent Lessons opened and reopened the same Part meaning
prompt at 0/10 subjects and 0/14 questions. No answers were submitted. Fixture
arguments select isolated storage and enforce denied external transport.

The before image uses accepted source `05356753`. The after images use the
production blob above. All captures contain synthetic data. The owner's phone
screenshot is excluded.

| Before, dark | After, dark | After, light |
| --- | --- | --- |
| ![Before](before-dark.png) | ![After dark](after-dark.png) | ![After light](after-light.png) |

[Retained Extra Study widget, dark](extra-study-dark.png).

Spoken VoiceOver, landscape, and physical-device visual acceptance were not run.
Phone installation is a separate delivery check.

## Integration check

Included accepted main `8c9aed93`, which changes Settings category icons and
Appearance row alignment. Re-ran the light Search / Settings catalog / retained
review-draft journey against that combined source: passed in 71.291 seconds,
with the complete focused wrapper passing. No Today production code changed
between the earlier acceptance runs and this integration check.
