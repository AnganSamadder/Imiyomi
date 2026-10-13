# Subject/common delivery evidence fidelity

Imported three evidence packets on October 13, 2026 from canonical commit `2224a4a6ea09f75ee522d7240125937ea25c79bb` into the `publish-subject-common-20261013` delivery worktree. All 159 imported files match their committed originals byte-for-byte.

## Imported artifacts

| Packet under `docs/acceptance/` | Files | Bytes |
| --- | ---: | ---: |
| `subject-adjacent-canonical-active-2026-10-13/` | 60 | 12,656,963 |
| `progress-critical-retained-empty-2026-10-13/` | 22 | 2,656,902 |
| `mock-common-named-accounts-2026-10-13/` | 77 | 30,503,543 |
| Total | 159 | 45,817,408 |

Before extraction, I checked all three destination paths and this receipt path. None existed. The committed packet entries were ordinary `100644` blobs. I imported only the three named directories with a scoped `git archive` extraction.

For each committed artifact, I compared the destination file's SHA-256 and byte length with the original Git blob at `2224a4a6ea09f75ee522d7240125937ea25c79bb`. Every comparison matched. A recursive destination check found no extra files inside the three imported directories. The table counts committed files and byte lengths only. It does not recount test executions, captures or acceptance results.

No relative Markdown link in the imported `.md` files resolves to an absent destination. This check covers local Markdown links, not external URLs, historical absolute paths in native receipts, or code/log strings that name files outside the retained packet.

## Preserved boundaries

The imported artifacts retain their exact original text, image bytes, metadata, source hashes, dates, test receipts and verification gaps. Historical source/build labels remain historical. Importing the evidence does not certify this delivery branch's current app, rerun any test, or create a new parity claim.

The delivery import excludes the current Community packet, older unrelated packets, the complete acceptance index, README and inventory, and all source, project and runtime files. Existing accepted source extraction changes belong to the delivery operator and were untouched. The operator owns index and link wiring.

This task used no GUI, Simulator, network, store, native build/test job, commit or push. It did not repeat the visual review or rewrite imported prose. The unslop edit applies only to this new receipt.

## Technical Analysis

- Problem: delivery packaging needed the accepted evidence without changing bytes or promoting historical verification claims.
- Solution: imported only the three committed subtrees, verified all 159 files against their original Git blobs, and checked local Markdown links. No imported content required a repair.
