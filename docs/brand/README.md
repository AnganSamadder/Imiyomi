# Imiyomi app icon

[The editable SVG](imiyomi-vertical-no-dot.svg) is the approved Kana-Kanji Cascade design. The original Neon designer removed the orange-red dot from variant B. The original A and B remain in the private design handoff under `rank-11-revision/`. Keep future vector changes with the designer.

| Source | SHA-256 |
| --- | --- |
| Original B.svg | `e77d408c89594eef279d702978099b7783d71ac6a79baf7b8054e8cd48e3b818` |
| Approved SVG | `0df0726a259e022c2f8ec752bf6f436fb0ee4f3d2f98ee1534e7ae29409fefe9` |

From the repository root on macOS, run `python3 scripts/render-imiyomi-icon.py` with Pillow installed to render the universal 1024 × 1024 RGB PNG. Add `--check` to verify the source hash, catalog slot, opacity and decoded pixels without writing. The handoff used macOS sips and Pillow 11.3.0. Check renderer differences before accepting any pixel changes.

The catalog supplies one full-color iOS icon. Check the system's default, dark and tinted treatments on the Home Screen before release. Historical icon prompts and screenshots describe earlier builds.
