# COMMUNITY-040 artifact QA — original 18-image packet

Reviewed 2026-10-11 by independent artifact reviewer. Scope: evidence commit `bc2dcb4bdf31eed9f4a9b98ffa4aadfb009067b1`, packet `docs/acceptance/community-spoiler-rendering-2026-10-11` in the community-spoiler-integrated-20261011 worktree. App under test is `d7a6cb3a0f1273937dcc4e9f4f828a4877dc167b`; this is not the evidence commit. No source re-review, UI interaction, build, test execution, network request or push was performed by this reviewer.

## Result

Scoped clear for the original 00–17 images and the packet's bounded claims. All 18 original PNGs were inspected at original resolution. No exposed credentials, personal account content or internal clipping of the inspected spoiler labels/answers was found. This is not a whole-route pass: COMMUNITY-040 remains partial.

Read README, manual-test-log, comparison, website-observation and automated README; corroborated automated summaries, test method records and retained build/test diagnostics. Website observations remain the root operator's recorded Helium interactions, not a new website observation by this reviewer. Local screenshot inspection does not independently reproduce those interactions.

## Original screenshot findings

| Image | Finding |
|---|---|
| 00 | First Hide spoiler and answer A visible in Light/default; labels fit. |
| 01 | First Reveal spoiler visible and answer A absent from its block. |
| 02 | First remains concealed while second answer B is revealed; supports independent state. |
| 03 | Outer answer, still-concealed nested control, media alternative, native destination and expanded inner details visible. Neighboring content is cut by the scroll viewport, not the spoiler's interior. |
| 04 | Nested answer becomes visible while outer content remains visible. |
| 05 | Outer concealment removes its answer and nested content; neighboring details remain separate. Disabled fixture mutation controls are visibly distinguished. |
| 06 | Safe destination is a native Topic view with synthetic author/body, not browser chrome. |
| 07 | First revealed control and answer fit in Dark/default. |
| 08 | First concealed control fits in Dark/Accessibility Medium. |
| 09 | First revealed control and answer fit in Dark/Accessibility Medium. |
| 10 | First concealed control fits in Light/Accessibility Medium. |
| 11 | First revealed control and answer fit in Light/Accessibility Medium. |
| 12 | Light/Accessibility Medium landscape first revealed block fits within visible safe area. Original exported pixels retain a portrait-sized, sideways canvas. |
| 13 | Same landscape control concealed; answer absent. |
| 14 | Dark/Accessibility Medium landscape first revealed block fits. |
| 15 | Opposite landscape first revealed block fits; no claim of upside-down portrait support follows from this image. |
| 16 | Top Replies shows synthetic post 2 and a revealed answer wrapping cleanly across two lines. |
| 17 | Restored topic header and post beginning visible. Spoiler controls are below the viewport: all-concealed state rests on the manual log's fresh AX observation, not these pixels. Missing category label versus earlier header is visible and already retained as a separate follow-up. |

All originals are 1206×2622 RGBA, fully opaque. PNG metadata contains sRGB plus EXIF ColorSpace=1 and dimensions only; no location/account metadata found. Synthetic author handles and fixture text are clearly synthetic. Existing local paths in build logs identify the already-known workspace, not an account credential.

## Technical Analysis — measured contrast

Method: Pillow read-only RGB sampling of unchanged original PNG pixels, no resizing, filtering, recoloring or image export. Coordinates use upper-left origin, half-open rectangles `(left, top, right, bottom)`. Control rectangle `(225,2060,900,2140)` covers the first “Hide spoiler” label; body rectangle `(125,2200,950,2300)` covers its revealed answer. Uniform background patch `(950,2070,1050,2120)` has 5,000 identical pixels in every sample. Glyph candidates must have a solid 3×3 same-RGB neighborhood, excluding antialiased edges. Contrast uses sRGB linearization (threshold 0.04045), luminance coefficients 0.2126/0.7152/0.0722 and `(Lmax+0.05)/(Lmin+0.05)`.

| Original | Solid glyph RGB | Background RGB | Ratio for control and answer | Solid 3×3 centers: control/body | First centers: control/body |
|---|---|---|---:|---:|---|
| 00 Light/default | 0,0,0 | 246,246,246 | 19.4316371255:1 | 1559 / 682 | (272,2076) / (235,2215) |
| 07 Dark/default | 255,255,255 | 47,47,56 | 13.2527368957:1 | 1559 / 682 | (272,2076) / (235,2215) |
| 09 Dark/Accessibility Medium | 255,255,255 | 47,47,56 | 13.2527368957:1 | 6795 / 5531 | (349,2066) / (151,2227) |
| 11 Light/Accessibility Medium | 0,0,0 | 246,246,246 | 19.4316371255:1 | 6795 / 5531 | (349,2066) / (151,2227) |

Each exceeds 4.5:1 for these sampled glyphs against its immediate solid background. This does not certify every text style, neighboring blue action, pressed state or every mode/state combination.

Sample SHA-256:

- 00: `cd060521b60cc10bf98723b5e1c025bbd09d55f0bb4b9213c850117ea9983412`
- 07: `e08736a88fc4d573103361269dadb85087f0b1e13bd484141bf81ddb0f278ce7`
- 09: `619a7ac627782f388766d59326282ecd31f9ffb6ddf6809f73da8420f35374c4`
- 11: `471d9eaff27d0c4fc7bb5af2da268337bdb5183b76873b3a1cf8467637bd6924`

## Claims and remaining gates

Automated result claims are appropriately bounded: focused-01 failed compilation before any tests (0/unknown); focused-02 records 10 passing distinct methods; neighbors-03 records 7 passing distinct methods, including the actual root-factory isolation test. Combined 17 methods is supported by the two test-node JSONs, not a claim that the initial selector attempt ran 17. Existing unrelated redundant-#require warnings are retained. No new tests were run for this review.

The website log distinguishes public read-only Helium spoiler/disclosure interaction from fixture-only hidden-link behavior. Screenshot omission is explained; desktop Light observations do not establish website mobile/Dark parity. The explicit native Reveal/Hide block is documented as an adaptation, not a blurred-browser visual match.

Keep unverified: spoken VoiceOver; direct touch scrolling; retained-instance HTML/post-ID replacement; the original packet's reload-once manual path; transient preparation state; every-state appearance matrix; every neighboring screen/control family; exact mobile website comparison. A screenshot cannot prove a tap or spoken announcement. The root log supplies the recorded interactions; no live mutation verification is inferred. New images numbered 18 onward are outside this original packet review and require a separate addendum.

Review discipline: applied code-review's evidence/claim separation without duplicating the already-cleared source review. Only this ignored reviewer report was authored.

## Separate addendum — reload captures 18–20

Requested after the original 18-image review. Read the complete `reload-manual-log.md` and inspected only these three new originals at original resolution, without re-reviewing 00–17. App/source identity remains d7a6cb3a and recorded compiled library remains 834563c1705ac7cfa3f37978d3b6c1dffc23cd09609ddb4d62e560150e5aa2d4. New process 55744 and namespace `community040-20261011-reload-manual-01`; Light/default/portrait, iPhone 17/iOS 26.0.1. Namespace nonexistence was not checked before launch, as the log explicitly records.

Scoped clear: no new privacy, layout or clipping finding in these three images. Image 18 (11:40:37 UTC) shows revision A and Synthetic answer A under Hide spoiler. Image 19 (11:41:07) shows revision B and Synthetic replacement answer under Hide spoiler, with answer A absent from that visible block. The longer replacement answer fits on one line. Image 20 (11:41:24) shows revision B, Reveal spoiler and no replacement answer in that block; surrounding text remains in order. The next independent Reveal spoiler is visible near the lower viewport. No text is clipped inside the audited controls; later content remains outside the scroll viewport. Synthetic author/handle, fixture counts and synthetic dates are unchanged; no sensitive account data is visible.

The screenshots support the captured before/after visual states, not the intermediate all-concealed transition on their own. That intermediate observation is in the root's fresh AX/manual record after actual Show Top Replies → Show All Posts taps. This filter path removes/remounts the first post. It verifies a manually exercised reload/remount path, not HTML-only replacement inside a retained renderer or replacement to a different post ID. Those latter checks, spoken VoiceOver, direct touch scrolling, other modes for this reload path and transient preparation remain unverified. No official content was edited; no live mutation is inferred. The new log correctly keeps whole COMMUNITY-040 partial.

All three original PNGs are 1206×2622, fully opaque RGBA; metadata is sRGB plus EXIF ColorSpace and dimensions only. No additional contrast measurement was needed for this addendum; the original four-mode measurements above are not relabeled as a full mode audit of reload states.
