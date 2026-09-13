# Original frozen-source catch-up

This record covers the first intake through `63aeb043`. The [later catch-up](catchup-2684c1ef.md) accounts for the newly authorized source through `2684c1ef` and the separately retained uncommitted evidence.

The retrospective source packages through PR #66 assemble the selected iOS checkpoint `63aeb0432b56f3cdef9d7bb3591e39c833785724`, with accepted safety adaptations and explicit archive-only exclusions. Publication dates are September 9–10, 2026; original implementation spans January–September and remains recorded in the private archive and each PR. Neither commits nor PRs were backdated.

The [development change index](change-index.md) covers the earlier foundations, behavior changes and specific fixes. Source-area packages below complete the later publication sequence. Related tests stay with their original implementations; larger mixed test files and composition files were retained together where splitting them would require new reconstruction. This is retrospective grouping, not a claim that the original developers worked in this PR order.

## Published source blocks

All rows below were reviewed as source packages, checked against their prepared source and scanned for secrets. No new build, test or Simulator pass is claimed for these rapid catch-up rows. Earlier scoped build/test evidence remains in the corresponding PRs and change index; it does not certify the final union.

| PR | Source or packaging change | Squash commit |
| --- | --- | --- |
| [#37](https://github.com/AnganSamadder/wanikani-mobile/pull/37) | feat(settings): schedule lesson and review reminders | `6cb48203` |
| [#38](https://github.com/AnganSamadder/wanikani-mobile/pull/38) | feat(settings): preserve preference save and recovery state | `09ff0e53` |
| [#39](https://github.com/AnganSamadder/wanikani-mobile/pull/39) | feat(settings): present preferences, appearance and safe handoffs | `849a2ac1` |
| [#40](https://github.com/AnganSamadder/wanikani-mobile/pull/40) | feat(extra-study): project saved progress and subject answers | `9de4caaa` |
| [#41](https://github.com/AnganSamadder/wanikani-mobile/pull/41) | feat(extra-study): retain local practice sessions and recovery | `a7b89e50` |
| [#42](https://github.com/AnganSamadder/wanikani-mobile/pull/42) | feat(extra-study): present practice questions and saved-session recovery | `2862b874` |
| [#43](https://github.com/AnganSamadder/wanikani-mobile/pull/43) | feat(dashboard): preserve original widget configuration | `443307ae` |
| [#44](https://github.com/AnganSamadder/wanikani-mobile/pull/44) | feat(dashboard): restore original loading and forecast owner | `3dc9c19a` |
| [#45](https://github.com/AnganSamadder/wanikani-mobile/pull/45) | feat(dashboard): restore original home screen and widget controls | `b5a6819d` |
| [#46](https://github.com/AnganSamadder/wanikani-mobile/pull/46) | feat(subjects): retain detail readers and note mutation recovery | `d71f1177` |
| [#47](https://github.com/AnganSamadder/wanikani-mobile/pull/47) | feat(subjects): present relationships, progress and editable notes | `eb2499be` |
| [#48](https://github.com/AnganSamadder/wanikani-mobile/pull/48) | feat(progress): present history, heat maps and level detail | `cc4e3cbc` |
| [#49](https://github.com/AnganSamadder/wanikani-mobile/pull/49) | feat(community): restore forum reading and rich content | `7a8fe2e3` |
| [#50](https://github.com/AnganSamadder/wanikani-mobile/pull/50) | feat(community): confirm external link navigation | `3285f112` |
| [#51](https://github.com/AnganSamadder/wanikani-mobile/pull/51) | feat(community): preserve post edits and uncertain outcomes | `c376a28c` |
| [#52](https://github.com/AnganSamadder/wanikani-mobile/pull/52) | feat(community): compose topics with draft recovery | `46b8c4da` |
| [#53](https://github.com/AnganSamadder/wanikani-mobile/pull/53) | feat(core): restore remaining cached readers and wire wrappers | `dc13f5ee` |
| [#54](https://github.com/AnganSamadder/wanikani-mobile/pull/54) | feat(subjects): restore catalog navigation and search state | `0f9b1761` |
| [#55](https://github.com/AnganSamadder/wanikani-mobile/pull/55) | feat(subjects): present the original catalog and search screens | `f4b5253a` |
| [#56](https://github.com/AnganSamadder/wanikani-mobile/pull/56) | test(auth): retain original cached-continuation cases | `b3685f1f` |
| [#57](https://github.com/AnganSamadder/wanikani-mobile/pull/57) | feat(onboarding): restore the native guide and saved progress | `a5ff95ef` |
| [#58](https://github.com/AnganSamadder/wanikani-mobile/pull/58) | feat(app): restore route catalog and strict fixture helpers | `f89a5f23` |
| [#59](https://github.com/AnganSamadder/wanikani-mobile/pull/59) | feat(app): preserve original bootstrap and account runtime source | `04e7e544` |
| [#60](https://github.com/AnganSamadder/wanikani-mobile/pull/60) | feat(theme): restore shared styling and generated assets | `0a08f5aa` |
| [#61](https://github.com/AnganSamadder/wanikani-mobile/pull/61) | chore(ios): retain original development and fixture commands | `4ec190b2` |
| [#62](https://github.com/AnganSamadder/wanikani-mobile/pull/62) | feat(fixtures): restore scripted study platform contracts | `91d1b13f` |
| [#63](https://github.com/AnganSamadder/wanikani-mobile/pull/63) | test(core): retain original wire and cached-history cases | `5f6103da` |
| [#64](https://github.com/AnganSamadder/wanikani-mobile/pull/64) | test(fixtures): retain original root and UI scenarios | `4e47cbfb` |
| [#65](https://github.com/AnganSamadder/wanikani-mobile/pull/65) | fix(ios): reconcile source membership and guarded test selectors | `be9c4b3b` |

The final comparison found two omitted shared helpers. [PR #66](https://github.com/AnganSamadder/wanikani-mobile/pull/66), squash `477e477e`, restores the original keyboard Done toolbar and subject/count badges with explicit target membership. Both source files match the frozen checkpoint byte for byte; this is a current publication omission repair. The assembled source checkpoint after that repair is `477e477e937f4904ef23f0c293677303aa1d4145`.

## Final source disposition

The [path-to-PR source index](provenance/source-blocks.json) accounts for all 279 intended iOS paths at the assembled checkpoint:

| Disposition | Paths |
| --- | ---: |
| Exact original copies | 141 |
| Recorded extraction or deduplication | 49 |
| Accepted overlay or earlier extraction | 27 |
| Accepted safety overlays | 4 |
| Accepted configuration overlay | 1 |
| Explicitly quarantined original paths | 26 |
| Explicitly archived legacy paths | 31 |

No unexplained source gap remains after PR #66. These categories describe source ownership, not active feature coverage. The complete 352-row requirement snapshot remains byte for byte unchanged, including metadata, order and verdicts. The remaining original inventory excludes 3,127 historical design/evidence artifacts, 22 empty placeholders and 65 paths outside iOS scope. They retain their archive dispositions and are not reintroduced into main. All 168 recorded publication overlay paths remain present; 12 changed in recorded successors and 156 retain their earlier blobs.

The earlier account quarantine covered 28 paths. Two original Community cleanup test files were retained with the Community source; the remaining 26 implementation/test paths stay quarantined. Keeping those tests does not activate the original account subsystem.

## Integration and verification limits

The accepted token, credential, account ownership, cache-write and default-deny fixture guards remain authoritative. Restoring the original composition did not switch the active app entry. The original AppContainer still uses older guarded constructors and accesses a helper that is fileprivate in the accepted composition. Original root Search calls expect the old initializer; the original Search view stays in Git but is excluded from compilation in favor of the accepted explicit-submit view.

Original Community account cleanup implementations remain archive-owned. Their retained tests and other mixed original fixture suites have not established current execution admission or passing behavior. Restored developer commands retain original workspace assumptions. Asset metadata does not supply missing artwork. The assembled source is not claimed to compile, run, or meet visual, accessibility or comprehensive product acceptance. Existing requirement verdicts remain unchanged.

The final source comparison accounts for exact copies, recorded extractions and deduplication, accepted overlays and explicit exclusions. It does not turn an adapted or inactive source file into a completed product capability. The original giant [archive PR #4](https://github.com/AnganSamadder/wanikani-mobile-archive/pull/4) remains closed without merging, and its exact head `32acc53070b743935214ae24b65e3b85d973ba67` is retained. Android remains parked at `fbf3a5f00bafcc07295985e54e7da33607962922` in the private archive.

## Ownership after publication

The publishing clone and its ignored `.local/project-ops/master-plan.md` retain the operational plan, evidence and source mappings. Publication used independently owned `publish/*` branches and protected squash merges. The temporary publisher finishes after this fixed checkpoint; it does not run a continuing intake loop.

Implementation remains paused by the owner. Its working tree, branch pointers, uncommitted captures, runtime sessions and devices remain with that task. The coordinator acknowledged this boundary on September 10. Later checkpoint `2684c1efda92e970a8506656b9b61a85ad8b64c9` is not imported. Future intake requires an explicit committed boundary; do not reset or rebase the original development checkout onto publication history.

Future implementation should use descriptive feature/fix branches, Conventional Commits, related tests and scoped PRs as described in [Contributing](../CONTRIBUTING.md). The repository remains private. PR-only squash merging, resolved review conversations, linear history and blocked main force pushes/deletion remain enforced, with no bypass actors. Both Actions workflows remain disabled under the owner's temporary policy, and hosted status checks are not required. Restoring CI requires agreement with the owner; publication did not change billing or purchase capacity.
