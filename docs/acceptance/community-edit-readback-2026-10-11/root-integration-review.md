# Root integration source checkpoint — October 11, 2026

Parent `18eee45730b9b7dadeb9f17ee615eab0c069a7aa`. Root owns AppContainer,
RootAppRuntime, CommunityHubView, root factory tests and declarative project.
Pure admission helper6 and accepted readback projection7 host domain tests are
historical source/domain results, not native integration proof.

The root now rejects a readback opt-in before production construction and resolves
its complete selection before fixture storage/recorders. Only the admitted local
base is decorated, using the same real isolated editing recorder. Ordinary and
production repositories are unchanged. Hub permits editing only the current
Topic1003/Post1 member, denies metadata/foreign/stale supplied posts, and tracks
the whole presentation path. Actual sheet dismissal after success may refresh
only that same still-visible path; existing topic generations supersede old reads.
The read owns existing failure presentation and never resubmits the accepted edit.

Independent code/spec review found one P2: the prior post-ID-only receipt badge
would falsely attribute the retained local edit to another topic's Post1. Fixed
by sharing the compound current-topic/member predicate between capability and
receipt presentation. Targeted correction review CLEAR at Hub blob
`ee317deed6e42cb468949806c60baf124b7fb5f8`, root test blob
`b3d3a2cf75245583cb29dd6cb1dfe14c2e07ac02`. Nil admission retains prior behavior.

The review also identified untested held-old-read, mid-refresh navigation and
read-failure contracts. Three focused tests are assigned in isolated branch
`test/community-readback-lifecycle-20261011`; integration/execution pending.
Two authored root tests cover the actual factory's scope/readback/receipt/relaunch
and every strict root factory's isolation. They are registered with existing
projection/admission classes in the strict scheme, not yet executed.

Swift syntax parsing of root/container/Hub/root tests and `git diff --check` pass;
XcodeGen from committed declarative configuration generates successfully. No
native typecheck, Simulator journey, final Helium comparison, appearance or
VoiceOver acceptance is claimed. `.onChange`/sheet ordering remains a real manual
gate, not proven by direct model invocation. COMMUNITY-017/041 remain partial.

## Technical Analysis

Problem: local accepted edit receipts were disconnected from reader content, and
post-only ledger identity cannot prove topic provenance. Solution: closed fixture
selection, current compound editor/receipt scope, accepted-only plain-text read
projection and visible-path-owned refresh. Native/server Markdown cooking and
production writing remain outside this bounded implementation.
