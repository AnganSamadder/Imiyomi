# Historical website reference recovery

October 6, 2026. Read-only local recovery inspection against canonical `e0dc0c99c0c6e0ed4a2775dac27709fec0d7802b`. The missing Extra Study wave40 and Community wave95/wave102 references are obtainable from local Git history. This report does not restore them, change inventory verdicts or establish a fresh website observation.

## Search boundary

The search began with the exact inventory paths and `rg --files --hidden --no-ignore` in these known sibling worktrees under `wanikani-mobile-publishing/.worktrees/`:

- `parity-extra-settings-auth-20260924`
- `parity-community-20260924`
- `correction-extra-study-catchup`
- `correction-community-catchup`
- `intake-2684c1ef-community`

No matching working copies were found there. Path-limited `git log --all` and `git ls-tree` then found the objects below in already-local source history. No fetch, checkout, history rewrite or original-file edit occurred. This is a bounded search, not a claim that no other local copies exist.

## Exact recoverable objects

The path prefix for this table is `apps/ios/designs/reference/parity/workstreams/`. Byte counts and blob IDs came from `git ls-tree -rl`. All five Markdown files were read completely. Their historical implementation/test claims were not reverified.

| Artifact under the prefix | Source commit | Blob | Bytes | Relevance |
| --- | --- | --- | ---: | --- |
| `extra-settings-auth/wave40/extra-study-website-observation-and-acceptance.md` | `cf0556300f1388b34b8ec158c42b669fab0df20c` | `3ddb2aeaf21dc972d1a0f75636de3e7f69136a62` | 4198 | Exact missing Extra Study reference. |
| `community/wave95/community-001-039-rendered-audit.md` | `74763d5ff16325092a4d606078567affc398444b` | `59254b7202b739311a0abc4ddd5514d42788d22c` | 11802 | Observation record associated with the search screenshot referenced by COMMUNITY-024/038. |
| `community/wave95/community-search-product-followup.md` | `8a8763ed85af1324aa02c41516761d79151860cd` | `f3943f1377e66109b0110034976d3a182b6d194e` | 4858 | Exact implementation reference from COMMUNITY-005/024/038; source and syntax claims only, not new website observation. |
| `community/wave102/website-observation.md` | `558112696936717eaf63a95c4bace8bd494b2e21` | `58d8cfcc299bb5de8bb8b271739d8dc0ff0e9d74` | 8287 | Exact missing COMMUNITY-005 observation; includes search predicates, scopes and responsive notes. |
| `community/wave102/community-024-implementation-log.md` | `5456d3b040faffe0faa32383a45441c34495a971` | `d05bb69aec1e96bd09df2136c3e1eaa832b4c426` | 5536 | Exact implementation reference; explicitly says RED/GREEN were unexecuted in that slice. |

The commits remain reachable through local `remotes/source/...` refs. Those ref names identify local history, not a new remote request or publication. Duplicate historical commits were present; the table selects one concrete object identity for each proposed recovery.

## Observation provenance and limits

The Extra Study text records Helium Computer Use on the public [Extra Study Knowledge article](https://knowledge.wanikani.com/widgets/extra-study/) at August 27, 2026, 16:02 EDT, in a 594 × 820 viewport. It describes Recent Lessons, Recent Mistakes and Burned Items, eligibility, cycle counts, interruption/resume, rollover and zero Review/SRS impact. It explicitly excludes live queue interaction and account-dependent transient states. Its saved screenshot shows the article heading and introductory paragraph; the lower-page lifecycle rules are supported by the written observation, not visible in that single frame.

The wave95 audit records signed-out Helium Computer Use at August 31, 2026, approximately 21:24–21:30 America/New_York, in a 594 × 820 viewport. Its public [kanji search](https://community.wanikani.com/search?q=kanji) frame shows retained query, Topics/posts scope, results, Relevance and Advanced filters. Inventory COMMUNITY-024/038 instead records 22:02 EDT. The differing timestamps are preserved as a provenance discrepancy; this recovery did not resolve which records the exact capture time.

The wave102 observation records signed-out Helium Computer Use on September 1, 2026, approximately 03:14–03:20 EDT, at 665 × 857 and 561 × 857. It describes public search, Posts/Categories/Users, advanced predicates, six sorts, category/user results and narrow-window stacking. It distinguishes narrow desktop windows from mobile emulation and leaves mutation-dependent states fixture-only. It is the later observation; wave95's older statement that only Relevance was observed must not override it.

The reviewed text contains public URLs, synthetic queries, source IDs, feature descriptions and historical limitations. No credential, cookie, email address or owner account value was found in these five files. General login-field labels are descriptions of public UI, not account values. This text privacy review does not automatically clear every linked image.

## Static screenshot inspection

Three exact image paths were exported with path-limited `git archive` to a fresh temporary directory and viewed as local files. This did not use the browser, Simulator, Computer Use or another agent's UI lease. No image was added to this report or copied into canonical evidence. The exported bytes matched their recorded SHA-256 values.

| Artifact under the prefix | Source commit | Blob / bytes | SHA-256 |
| --- | --- | --- | --- |
| `extra-settings-auth/wave40/website/EXTRA-001-018-021__website__public-extra-study__helium__2026-08-27.jpeg` | `cf0556300f1388b34b8ec158c42b669fab0df20c` | `d30993377352a70d5e3234674fb9194ded7efe83` / 101550 | `e1586ddf0556742d739f88645c2b19e2910289a6d9330d0fe793df4f5d802273` |
| `community/wave95/website/COMMUNITY-005-024-038__website__signed-out-search-kanji__helium__2026-08-31.jpeg` | `74763d5ff16325092a4d606078567affc398444b` | `d1e9500fe30ce7fddfdd4964cea02be947e95a95` / 106994 | `c8c8bfd47dbe3bc7167a2bb7cb8455517197ed98eb5fc313ddc7f202956d821e` |
| `community/wave102/website/COMMUNITY-005-024-038__website__signed-out-advanced-search__helium__2026-09-01.jpeg` | `558112696936717eaf63a95c4bace8bd494b2e21` | `37681bf2894a4c9a6b541f50600d196a44246ccd` / 107104 | `56053d8c0ded024531c34363b9c24ab2f69c5bcb7cae653772b9e8882c870abc` |

The page content inspected is public. Community captures visibly show signed-out controls. No owner identity, token, cookie, email, subscription detail or credential appeared in these three images. All retain browser chrome; the Extra Study and wave102 frames also retain unrelated truncated tab titles. Those headers add no parity value, and their context has not been certified. Recommend text-only recovery first. Keep the raw images in history unless the integrator chooses a separate reviewed derivative or fresh capture. Do not relabel a cropped derivative with the original hash.

## Proposed recovery, pending integrator review

Restore only the five reviewed Markdown blobs to their exact original repository paths in the first table. That preserves existing inventory references and source-relative image links. Add this provenance report alongside them and clearly retain their historical dates and partial/unexecuted claims. Image links would remain unavailable in canonical until separately approved; label that limitation rather than claiming a complete recovered packet. Do not copy the temporary extraction as final evidence.

Fresh read-only Helium comparison remains required before current parity acceptance. Recovered text supplies historical acceptance criteria and removes the claim that these sources are lost. It does not prove that today's website, current native implementation, appearance, keyboard behavior, loading/error states or accessibility match. Community's exact current search scope labels and advanced controls merit a fresh rendered check because the two historical captures differ. Extra Study's lower lifecycle text should be observed again when comparing the final native study flow.

## Technical Analysis

Problem: canonical inventory links point to files omitted from the current checkout, making obtainable historical observations appear unreadable. Local source history still contains the exact referenced objects.

Solution: record the source commits, blobs, byte counts, privacy inspection and limits before any recovery copy. Only this new report changed. No source, inventory, current evidence verdict, live account, build, test or UI state changed; nothing was pushed.
