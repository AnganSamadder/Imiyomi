# First category fix — manual acceptance failed

2026-10-11 approximately11:54–11:57UTC. Committed217d852e (product274e7971),
strict built/installed compiled library SHA256
`5b173cfce8d5a6daf486bf5139f303f4029e988947f9f20b8852976501739e07`.
Installed bundle48A4A5D8-6FF8-49AB-AD14-4EB7C1EF987B, owned67109 device,
iPhone17/iOS26.0.1/23A8464, Light/default/normalportrait/softwarekeysOFF.
Retained `community040-20261011-static-manual-01`, no reset/reseed.
FixtureAccount/Authenticated/communityLoaded/static overlay; argv/allthree guards
verified before manual input and same-namespace reconstruction64977→66118.

Actual Computer Use, not XCUITest:

1. Launch into saved topic1003/all posts. Two posts/revisionA/all spoilers concealed
   restored, but Japanese Language absent from pixels and AX. Expected category
   label did not appear. Screenshot00 records this failed healthy restoration.
2. Tap actual observed Show Top Replies. One second post/server-ranked filter
   appeared and Japanese Language became visible. Screenshot01 records action-
   driven hydration; this does not repair the failed initial restoration.
3. Guarded terminate/relaunch same namespace without resetting filter. Topic1003/
   Top Replies/one concealed second post restored, but category absent again.
   Screenshot02 records failure with a retained ranked filter too.

All screenshots use prefix COMMUNITY-037 and reside in simulator/. Screens00–02
respectively: first-fix-restored-category-still-missing-light-default,
first-fix-filter-action-hydrates-light-default,
first-fix-top-replies-relaunch-still-missing-light-default. Exact capture UTC times:
00 11:54:10, 01 11:56:31, 02 11:57:09. No write control tapped,
no live account/transport/credential or other namespace touched.

The exact16-method GREEN supports only its tested seams: five category plus seven
spoiler, three fixture-admission and one actual-root isolation checks. It does not
override this routed-app failure. First fix remains unaccepted.

Next hypothesis: initial SwiftUI task cancellation prevents its structured metadata
child from finishing while the saved leaf remains visible. This is an inference
from the task ownership code and initial-vs-explicit-action difference, not a runtime
trace. A focused cancellation contract and manual reconstruction must verify the
next candidate. No timer, forced navigation refresh, saved-store reset or view-
observer workaround is justified by this evidence.
