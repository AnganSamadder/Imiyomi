# Review refusal evidence reconciliation

This append-only index update starts at `aae6c04f64c11bac40d1c983cab9957ee8a4e54d`, in a new isolated branch. Prior worktrees are untouched; existing critical packet entries are unchanged. Only `apps/ios/designs/reference/parity/evidence-index.json` and this note change.

| Index count | Previous | Current | Added |
| --- | ---: | ---: | ---: |
| Packets | 65 | 70 | 5 |
| Linked requirement IDs | 145 | 145 | 0 |
| Observations | 549 | 555 | 6 |

Every existing packet object and requirement observation prefix remains verbatim. Four observations append to `REVIEW-029`, two to `REVIEW-015`; both retain `verdictEffect: none` and partial inventory verdicts. The earlier `e9788875` enabled-Retry failure stays intact. The new repair does not rewrite that historical observation.

## Immutable evidence boundaries

- [Initial RED](executed-red/README.md), retained at `6219066a96c6a32cc08d0b3e7846fa359128c579`, native `e9788875b110915352b652c9489d55e693e50b70`: three methods/four executions, one pass and two methods/three failed executions. Five permanent-refusal assertions reproduce the product defect. Two transient save-count assertions are control mistakes, not product failures. Seven messages remain retained.
- [Corrected RED](executed-corrected-red/README.md), retained at `853a7dc3640107b30c207dbbd8c4a652956f1b4b`, same native `e9788875`: three methods/four executions pass; only the permanent-refusal method fails six assertions. Supported spy clearing fixes the control before source repair. Critical preservation, transient/nil-reason and fixed-clock 429 checks pass. Original product expectations and initial raw RED remain intact.
- [Passing-after](executed-green/README.md), native `004e775b0b256c1be8e86f360f4dd0a73501be9c`: eleven methods/thirteen executions pass. Typed safe refusal blocks programmatic load Retry without another queue request or recovery write. Cancellation, ordinary retry and 429 controls pass alongside account/admission/isolation neighbors. This is focused incremental automation, not a clean build, full suite, manual acceptance or accepted-submission/reconciliation proof.
- [Manual packet](manual/README.md), native `004e775b`, installed dylib SHA-256 `145f5491e8aff97a0ec3b210a32d18144bfe830f0c61f11ed185d922792fe501`: five root-inspected PNGs and actual visible-card AX actions. Disabled Retry/full reason reached in Light/Default, Dark/Default and Dark/Accessibility Medium. Dark Last Answers opened with No attempts yet; the heading's secondary Cancel dismissed it and returned to refusal. No disabled button was forced, and no filled-history or general navigation acceptance follows.
- [Blocked Helium attempt](official-postimplementation-attempt.md), native context `004e775b`: public Last Answers URL/title reached, but the content and article AX remained blank after one reload. This is blocked comparison evidence, not a rendered article or official empty-state match. The earlier Item Lists render and September references cannot replace it. No durable browser PNG exists; the cause remains unknown.

Both IDs remain partial. Fixture refusal protects an unsupported study persona; it has no live website equivalent and is not an exclusion. Deep routes, keyboard/focus, scrolling, full appearances, filled history, larger-text history sheets, spoken VoiceOver and final website comparison remain open. This registry records no live mutation or study-capable lifetime-statistics acceptance.

## Static verification

Read complete initial RED, corrected RED and GREEN log/summary/tree sets and all five linked notes. Validation checked the five exact tracked packet paths/blobs, native source commits and Review view-model paths, retained boundary commits, all packet references, 24 linked relative paths, and five PNG signatures/dimensions. Raw summaries distinguish methods from executions; trees retain seven, six and zero failure messages respectively. No duplicate screenshot review or new execution occurred.

Compared all 65 old packet objects, all 145 requirement prefixes and unchanged index metadata to `aae6c04f`, including raw-text preservation checks. Inventory JSON bytes match the committed baseline exactly, SHA-256 `287a01da0af4c586d8e7e321c27e59bc4bb81cfa5c6f77d6f5de9d8193b8ed12`; current fully verified remains 0. There is no tracked `apps/ios/designs/reference/parity/inventory.md` at this base; none was introduced or changed.

`git diff --check` passed. No source, tests, project, generated/shared files or inventory edits; no build, Simulator, Helium, network or push. Link/preservation checks are not new product or website acceptance.

## Technical Analysis

- **Problem:** The registry retained the critical enabled-Retry discovery but did not link the subsequent Review request-count baselines, bounded repair, manual history checks or blocked final comparison.
- **Solution:** Append five immutable packets and six scoped observations, preserving the initial control mistake, corrected RED, later passing evidence and unresolved comparison limits without promoting verdicts.
