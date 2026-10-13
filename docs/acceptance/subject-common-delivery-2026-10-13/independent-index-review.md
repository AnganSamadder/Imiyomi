# Subject/common delivery packet and index audit

One actionable documentation finding. The expected index totals and packet references pass. The registry is byte-unchanged from the accepted base, but contains 375 unique IDs, not 366. This audit wrote only this new proposal in the isolated `progress-critical-retained-empty-20261013` QA tree. Delivery source, packets, index and other proposals remain untouched.

Reviewed delivery tree is `publish-subject-common-20261013`, source HEAD `b8e839e2a0952713a6daa0e2e97ed0b2565235cf`. No image or source review was repeated. No native job, GUI, Simulator, network, owner/fixture-store, commit or push operation was performed. Checks read JSON, Markdown, Git metadata and path existence only.

## Finding

[P2] `apps/ios/designs/reference/parity/README.md:3` says the registry has 366 stable IDs, including five Community discoveries. The newly added delivery paragraph repeats "registry's366IDs" at line 10. Actual `inventory.json` has 375 items and 375 distinct IDs. Its declared total is also 375, comprising 357 inherited requirements and 18 discoveries: four Extra Study and fourteen Community IDs, COMMUNITY-040 through COMMUNITY-053.

The extra nine relative to that README wording were already present in accepted `a94f09e6`. Both its registry blob and the current working registry blob are `1d72665ee1e2e0ed20994444d94053017ddfa350`. This is stale documentation, not nine IDs added by this delivery. Root should correct the README count/composition and the repeated delivery claim without deleting, restoring or reclassifying registry rows. The requested "unchanged 366 registry" cannot be certified; "unchanged 375 registry" is supported by exact byte equality.

No other actionable finding was found in this bounded packet/index audit.

## Exact checked counts

| Boundary | Packets | Linked IDs | Observations |
| --- | ---: | ---: | ---: |
| Committed b8e839e2 index before pending imports/current packet | 103 | 178 | 828 |
| Working index excluding the fresh delivery packet | 106 | 182 | 859 |
| Current working index | 107 | 184 | 886 |

All 107 packet IDs are unique. The three imported packets contribute exactly 31 observations: common named accounts 21, Critical retained-empty 6, canonical Subject adjacent 4. The fresh `subject-common-delivery-2026-10-13` packet contributes exactly 27 observations across 18 linked IDs: 17 manual, 6 automated and 4 website. SUBJECT-014 and SUBJECT-020 are the two additional index IDs after the imports.

All 184 requirement entries have `verdictEffect: none`. No previous packet entry or observation was removed or changed compared with the committed b8 index. No index requirement or capture ID is absent from the registry, and no observation names an unknown packet. The unchanged full registry blob also proves that verdicts, subgates and exclusions were not promoted or altered by this delivery. The manifest's `wholeInventoryVerdictPromotion` is false.

## Reference and receipt checks

- All six paths in the fresh packet's index entry exist: its comparison plus five related artifacts.
- All 49 manifest capture paths exist, with 49 records split into 45 native manual captures and four Computer Use website captures. This was an existence/metadata check, not another image inspection or image-hash review.
- Both local Markdown links in the fresh packet resolve. All 17 manual observation lists match the manifest's ID-specific native capture suffixes exactly. No mapping mismatch was found.
- All eight retained initial/cold admission receipt files parse and contain five true checks each. Their truth is recorded evidence; this audit did not inspect a running process.
- The native receipt and JSON summary agree on 13 passing methods, zero failed/skipped/expected failures. Three dynamic methods account for eleven parameter runs, so ten nonparameter methods plus eleven expanded runs gives 21 executions. The raw log has 61 lines. Build summary says succeeded, zero errors, two warnings and zero analyzer warnings. This is not a full-suite or final clean-build result.

The index's 27 observations are ID-specific links to those artifacts. They are not 27 extra captures, tests or independently executed journeys. Prior source packets retain their original source identities and do not become b8 runtime evidence.

## Scoped acceptance limits

The acceptance, comparison, manual log, manifest and independent QA report consistently identify b8e839e2 and preserve separate automated/manual/reference evidence. The packet documents 42 Light/default native captures and one each Dark/default, Dark/Accessibility Medium and Light/Accessibility Medium. Only held Retry-loading has fresh four-mode evidence. It does not recertify every route or the older appearance families.

The initial unintended release, refused stale-index click, inert drag/swipe and blocked held Progress tab action remain in the records. Capture 02 is 503/error evidence, not initial-loading credit. The cold Room-to-Part-to-Back sequence establishes view-owned cancellation; it is not a blanket claim that button-created Retry tasks cancel on navigation. Cold identity/progression and Today counts are credited, while scroll offsets, previous-tab restoration and complete cold Progress readback remain unverified.

The current public Room/composition/Part and Item Spread guide references retain the original whole-browser dimensions and responsive-toolbar context. They do not establish matching owner progression, lifetime history, live held/503 states or a live responsive Dashboard widget. Synthetic level, neighbors, shortened content, Roof reading and information-order differences remain explicit. No spoken VoiceOver, measured contrast/targets, full keyboard journey, alternate orientation/device, live account mutation, native resurrection or whole-inventory acceptance is claimed. The release overlay remains an obstruction, not an approved full-layout result. No exclusion is inferred.

This report relies on the completed independent 49-image review for pixels, hashes, dimensions, mtimes and retained binary inspection. It neither repeats nor broadens that review.

## Checked document identities

Git blob hashes at audit time:

- `evidence-index.json`: `a64e2f14d814a98df16329f6881179e536b17049`
- `inventory.json`: `1d72665ee1e2e0ed20994444d94053017ddfa350`, identical to accepted a94f09e6
- parity `README.md`: `874a79ca0e78993522765618a47440d142ad3b1c`
- fresh delivery `capture-metadata.json`: `78b8d7b393bc94fd765f6fc0992e6165a64cd731`

Technical Analysis:

- Problem: the index additions are structurally consistent, but stale README wording misstates the preserved registry size.
- Solution: audited counts, preservation, mappings and references; recommend a documentation-only correction to 375 while leaving the registry and scoped acceptance limits unchanged.
