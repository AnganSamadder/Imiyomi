# Critical evidence index reconciliation

This append-only reconciliation starts at `71eb5bf8050e66a7a366a84b80fa0ae4e982d05e`. It adds the committed critical evidence below to `apps/ios/designs/reference/parity/evidence-index.json`. It does not import the newer Burned or Community registries, change inventory rows, or grant acceptance.

| Index count | Previous | Current | Added |
| --- | ---: | ---: | ---: |
| Packets | 59 | 65 | 6 |
| Linked requirement IDs | 141 | 145 | 4 |
| Observations | 532 | 549 | 17 |

The existing 59 packet objects and 141 requirement objects, including observation prefixes, remain verbatim. The index's historical header/source boundary stays unchanged. All four newly linked IDs have `verdictEffect: none`. Inventory bytes and historical verdicts are unchanged; `currentFullyVerifiedByThisReconciliation` remains 0.

Inventory SHA-256 before and after:
`287a01da0af4c586d8e7e321c27e59bc4bb81cfa5c6f77d6f5de9d8193b8ed12`.

## Newly indexed boundaries

- [Initial actual-root RED](executed-red/README.md), native `784e61d3b4f7596eea987d8ea65733532e90e991`: one failed method/execution, 42 assertion messages. Links `TODAY-011`, `PROGRESS-006`, `SUBJECT-037`.
- [Mixed refusal RED](executed-refusal-red/README.md), native `af9a63244ba9d51f028d88f737b0eabf6fec397d`: three methods/four executions pass; one method fails four Lesson reason/Retry assertions. Adds those three IDs and `REVIEW-029`. The Review assertions did not test its rendered Retry control.
- [Focused passing-after](executed-green/README.md), native `e9788875b110915352b652c9489d55e693e50b70`: eight methods/nine executions pass, with unchanged expectations and reader/admission/refusal/neighbor checks. Links the same four IDs. Actual-root factory evidence supports automated isolation, not manual acceptance or supported lifetime-statistics mutation.
- [Reachable manual checks](manual/README.md), the same native `e9788875` and installed dylib SHA-256 `a9973c9f72b32eae5674309864241bdb21de3a7d14fa5a200f86488701be1da5`: four retained PNGs. Lesson reason/disabled Retry reached through visible Today cards in Light/Default, Dark/Default and Dark/Accessibility Medium. Light Review Retry remains enabled and returns to refusal, a known mismatch. Links `TODAY-011` and `REVIEW-029` only; critical list/Room were not reached.
- [Public Helium pre-observation](official-observation.md) and [post-implementation recheck](official-postimplementation-observation.md) each link `TODAY-011` and `PROGRESS-006`. Root observed the public Item Lists intro; complete AX article exposed threshold/order/list semantics. Lower artwork, authenticated owner values, durable browser PNG and final native comparison are not proved. Packet product SHAs identify native context, not website source or a passing native result.

All four IDs remain partial. The read-only critical seed's declared 42% counters/streaks and dates are synthetic. These records do not establish official lifetime formulas, a study-capable fixture, manual Room/critical-list acceptance, full appearances, scrolling, responsive website behavior or spoken VoiceOver. Fixture refusal has no live website equivalent and is not a product exclusion. The retained `e9788875` Review Retry mismatch must not be overwritten by evidence for a later repair.

## Static verification and ownership

Read-only validation parsed both JSON files, compared all old index objects and their raw text prefixes to `71eb5bf8`, and compared inventory bytes directly to that committed blob. It checked each new packet's exact tracked path/blob, all three native commits and their AppContainer/RootAppRuntime paths, packet/requirement references, 19 linked relative paths, retained log/summary/tree paths, and the four PNG headers/dimensions. Raw summaries distinguish methods from device executions; test trees contain 42 and four failure messages respectively.

`git diff --check` passed. Only the evidence index and this new note changed. No source, tests, project, generated files or inventory edits; no build, test execution, Simulator, Helium, network, push or new screenshot review. These checks establish link integrity and preservation, not a new runtime or website observation.

## Technical Analysis

- **Problem:** The critical branch's 59-packet registry did not link its committed initial reader failure, bounded repair/refusal results, reachable manual checks or limited public observations.
- **Solution:** Append six immutable packet references and 17 scoped observations across four IDs, retaining the Review Retry failure and all acceptance limits without replacing existing evidence or verdicts.
