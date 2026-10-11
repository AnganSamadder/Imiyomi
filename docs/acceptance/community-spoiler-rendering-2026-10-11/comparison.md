# COMMUNITY-040 sequential visual and semantic comparison

Official rendered public76043 in Helium: website-observation.md. Native committed
d7a6cb3a, manual actions and18 originals: manual-test-log.md. Before/native/after
observations were made on October11, not borrowed from the upstream source.

| Boundary | Website directly observed | Native directly exercised | Verdict / adaptation |
| --- | --- | --- | --- |
| Default concealment | Blurred example; AX Show hidden content, no body child. | Reveal/Concealed; answer, nested controls/link/media absent. | Semantics match within observed synthetic boundary. |
| Reveal / conceal | Read-only click reveals body/container; second click reblurs/removes text child. | Explicit Reveal/Hide changes body/AX and removes descendants. | Explicit native button replaces clicking blurred text; clearer action, no pixel imitation. |
| Details independence | Nested Example disclosure expands while spoiler stays blurred. | Inner details expands while nested spoiler stays hidden; parent Hide removes both. | Separate disclosure ownership matches; deeper synthetic nesting extends the observed example, not live-verified nested spoiler. |
| Order / grouping | Public guidance groups body and disclosures in pale neutral panels. | Before/control/after source order; tinted rounded native containers, system typography. | Inline blurred runs become native blocks, increasing spacing; no text omission in exercised fixtures. |
| Safe links | Public demonstration had no link inside spoiler. | Revealed9001 link opens native topic; Back resets all spoilers. | Fixture-verified, not a live link-in-spoiler observation. |
| Appearance / text | Desktop Light only; no authenticated settings changed. | Four appearance/text combinations, AXM two landscapes. | Native adaptation inspected; website Dark/mobile/large-text match unverified. |
| Reconstruction | No website reload persistence claim tested. | Same namespace restores topic/two posts, all spoilers hidden. | Conceal-on-relaunch intentional privacy adaptation. Category loss remains a separate gap. |

No missing functionality is excused by native styling. Exact authenticated editor,
all replacement/transient/VoiceOver states and direct touch scrolling remain
unverified. Public source instructions and automated parser contracts support,
but do not replace, the manual boundary above. No live account mutation performed.

## Technical Analysis

Problem: generic inline flattening exposed spoiler text/actions, and nested block
wrappers flattened details. Solution: typed, scoped spoiler parsing plus absent
hidden descendants and payload/post identity ownership; narrow structural recursion
preserves details. Root adopted a DEBUG-only read-only fixture and corrected its
explicit XcodeGen source membership. Focused contracts prove parser/admission/
root isolation; actual taps prove the enumerated view-state transitions. They do
not prove all parity requirements or spoken accessibility. Source and one fixture
boundary review are clear; one artifact QA remains pending.
