# Data rights and credits · private

**Build 2 decision.** Production omits pitch downloads, old dictionary caches and automated Patterns of Use extraction. It retains only revision-pinned, credited KanjiVG diagrams. The original investigation below covers Build 1. Verify the actual package, distribution terms and permissions separately before inviting anyone.

## What was inspected

Build 1 used mutable URLs. The following public snapshots were checked on 13 December 2026. Each file’s Git blob ID matched the tree at the linked commit. The hashes cover raw bytes. Earlier downloads may differ.

| Input | Repository commit and path | Last commit touching this file | Bytes and SHA-256 |
| --- | --- | --- | --- |
| 10ten Japanese Reader, `main` | [73cba29b03e8e53142154239bd08595675806a87](https://github.com/birchill/10ten-ja-reader/tree/73cba29b03e8e53142154239bd08595675806a87/data) · `data/words.ljson` | `89b2f2420033f35cdd5063f646c91a8322851c34` | 32,564,916 · `81f42383373ac2d46687b2882a412504c33216d1fcdb390946f493d1c280858a` |
| Kanjium, `master` | [9ebca4589565c696e7c39e089e2e928ad65f678c](https://github.com/mifunetoshiro/kanjium/blob/9ebca4589565c696e7c39e089e2e928ad65f678c/data/source_files/raw/accents.txt) · `data/source_files/raw/accents.txt` | `685d4d723d6d20bf9beb169103aeac188eb067ad` | 3,226,405 · `8bd0dd127dab32ceec94cb03ab1ba6b68858ea73421dfa1731af2f373deb4f20` |
| KanjiVG, `master` sample only | [9b39713b8901dbd8ac7fc69d27935168e3e44553](https://github.com/KanjiVG/kanjivg/tree/9b39713b8901dbd8ac7fc69d27935168e3e44553/kanji) · `kanji/04e00.svg` | `d95a97627fd9fe5b2c8d06ca81e38149609c0c1e` | 1,906 · `3dd10544e685a2e06184ca52ac2df5d881d4b92b566b94ada976f48d9e3625e4` |

## Pitch data

**10ten / JPDict.** The percent-encoded project name resolves to `birchill/10ten-ja-reader`. Its [snapshot script](https://github.com/birchill/10ten-ja-reader/blob/73cba29b03e8e53142154239bd08595675806a87/scripts/update-snapshot.ts) reads the English JPDict word feed from `data.10ten.life`, sorts entries and removes IDs, cross-references and antonyms. Imiyomi fetches the resulting GitHub file directly. The feed host is upstream of 10ten. It is not an Imiyomi request destination.

The [database credits](https://github.com/birchill/10ten-ja-reader/blob/73cba29b03e8e53142154239bd08595675806a87/src/options/DbStatus.tsx) and [English attribution entries](https://github.com/birchill/10ten-ja-reader/blob/73cba29b03e8e53142154239bd08595675806a87/_locales/en/messages.json) point to JMdict/EDICT for words and Kanjium for pitch. Other 10ten databases are outside this loader. The extension’s [GPL-3.0 license](https://github.com/birchill/10ten-ja-reader/blob/73cba29b03e8e53142154239bd08595675806a87/LICENSE) does not establish a blanket license for the combined word file. Confirm rights to the compiled snapshot, any additional fields, prior modifications and exact input editions with its maintainer. Do not infer the historical feed edition from today’s version endpoint.

**Kanjium.** Its [README](https://github.com/mifunetoshiro/kanjium/blob/9ebca4589565c696e7c39e089e2e928ad65f678c/README.md) explicitly identifies the raw accents file, credits Uros O. for additions, specifies [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) and distinguishes third-party inputs. Credit the pitch additions in About or on the site and in the store description. Confirm which dictionary material underlies this file. Skipping 10ten does not settle those rights. Conversely, Kanjium credit still matters when only the 10ten snapshot is used.

**Dictionary material.** The Electronic Dictionary Research and Development Group owns the relevant [JMdict/EDICT](https://www.edrdg.org/wiki/index.php/JMdict-EDICT_Dictionary_Project) data. Its [licence statement](https://www.edrdg.org/edrdg/licence.html) covers the Japanese and English components and derivatives under CC BY-SA 4.0. Other language credits can differ. Acknowledge applicable files and ownership on a menu-accessible screen, in documentation, publicity and on the site. Link the dictionary documentation and licence. Include these credits beyond the launch screen. See [EDRDG’s samples](https://www.edrdg.org/edrdg/sample.html).

**Changes to document if retained.** Imiyomi pairs written forms with applicable readings, normalizes kana, extracts and deduplicates pitch positions, stores a compact index, filters out-of-range values and derives mora patterns. It omits definitions from the cache. After confirmation, pair the following wording with the applicable source, documentation and licence links above.

> Imiyomi uses JMdict/EDICT word data from the Electronic Dictionary Research and Development Group via the 10ten Japanese Reader JPDict snapshot. Uros O. provided the pitch accent notation through Kanjium. Imiyomi normalized readings and converted accent positions to a compact index and pitch patterns.

Adjust for the actual inputs. Preserve source notices and prior modifications. Determine which outputs are shared adaptations, including any substantial database extraction under [CC BY-SA 4.0 sections 3–4](https://creativecommons.org/licenses/by-sa/4.0/legalcode.en). Apply the appropriate ShareAlike licence and link it for shared adaptations. Avoid additional restrictions on recipients. Review any store or distribution restrictions before packaging derived data. The dictionary licence does not by itself require opening the app source.

## Stroke order

[KanjiVG](https://kanjivg.tagaini.net/) credits Ulrich Apel, © 2009–2026, under [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/). Preserve the individual SVG headers, whose years can differ. The [sample header](https://raw.githubusercontent.com/KanjiVG/kanjivg/9b39713b8901dbd8ac7fc69d27935168e3e44553/kanji/04e00.svg) asks for a KanjiVG credit in the copyright header and a project link. The app caches source SVG text. [SubjectDetailsPanel](../../apps/ios/Imiyomi/FeaturesApp/Reviews/Views/SubjectDetailsPanel.swift) extracts paths, recenters, scales, restyles and animates them. Treat the rendering as adapted for release review. Include title, author, source and [licence terms](https://creativecommons.org/licenses/by-sa/3.0/legalcode.en) with the change notice. If approved, the notice could read as follows.

> Stroke diagrams use KanjiVG © 2009–2026 Ulrich Apel. Imiyomi resized, centered, restyled and animated the paths. The original diagrams and these adaptations are available under CC BY-SA 3.0.

[StrokeOrderProvider](../../apps/ios/ImiyomiCore/Managers/StrokeOrderProvider.swift) pins the [upstream set](https://github.com/KanjiVG/kanjivg/blob/9b39713b8901dbd8ac7fc69d27935168e3e44553/README.md). It rejects a mismatched final URL, character, missing license or unrecognized copyright notice. It ignores unversioned caches. The [About page](../../apps/ios/Imiyomi/FeaturesApp/Settings/Views/ImiyomiAboutView.swift) links the source revision, project and license. The audited sample does not establish coverage of the entire corpus.

## WaniKani and final checks

- Credit Tofugu LLC for WaniKani study content via [API v2](https://docs.api.wanikani.com/20170710/). Keep the unofficial relationship prominent under the [branding rules](https://docs.api.wanikani.com/20170710/#branding-rules). Follow [API terms](https://www.wanikani.com/terms#g-api-terms) and access limits. No general republication licence for lessons, media, illustrations or forum posts was established. Keep personal material and third-party art out of the site. Build 2 sends connected users to the official forum in their browser. Keep real posts and screenshots of them out of the app and release materials. Verify permission under the [Community terms](https://community.wanikani.com/tos) before restoring the reader for real accounts.
- [WaniKani’s scraping terms](https://www.wanikani.com/terms#5-scraping) distinguish API access. Production no longer requests [Patterns of Use](../../apps/ios/ImiyomiCore/Repositories/Implementations/OfficialUsagePatternRepository.swift) HTML. Retain direct official links and API context sentences. Require permission before enabling any website extraction.
- [PitchAccentProvider](../../apps/ios/ImiyomiCore/Managers/PitchAccentProvider.swift) has no approved production revision. Keep old JPDict and Kanjium caches unused. Require precise rights, immutable source and complete notices before reenabling either. Test cache isolation and the [current credits](../../apps/ios/ImiyomiCore/Managers/LinguisticEnrichmentManager.swift) against both clean and upgraded builds.
