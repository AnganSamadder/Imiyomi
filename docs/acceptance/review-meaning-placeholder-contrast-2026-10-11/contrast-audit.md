# Independent contrast and artifact audit

October 11, 2026, approximately 10:50 UTC. One independent reviewer
(`today_progress_next`) inspected all nine new original PNGs at their full
1206×2622 resolution and read the complete manual log, comparison and README.
No UI reenactment, code change, network request or native build occurred in that
review lane. Root's actual interactions are recorded separately in the manual log.

| Original mode (00–03) | Solid glyph / background RGB | Ratio | Solid interior centers |
| --- | --- | --- | --- |
| Light/default | (25,25,31) / (255,255,255) | 17.49748158:1 | 1,319 |
| Dark/default | (240,240,247) / (44,44,46) | 12.28559741:1 | 970 |
| Dark/Accessibility Medium | (240,240,247) / (44,44,46) | 12.28559741:1 | 5,203 |
| Light/Accessibility Medium | (25,25,31) / (255,255,255) | 17.49748158:1 | 5,708 |

Pillow raw RGB; PNG sRGB intent 0 and EXIF ColorSpace 1. Half-open glyph rectangles:
00/01 `(150,940,700,1020)`, 02/03 `(150,1080,900,1190)`. Background rectangles:
00/01 `(800,970,900,1000)` (3,000 uniform pixels), 02/03
`(850,1100,1000,1150)` (7,500 uniform pixels). Matching solid 3×3 glyph interior
centers exclude the pink caret, AutoFill overlay and antialias edges. Channels
normalized to [0,1], linearized as c/12.92 if c≤0.04045, otherwise
((c+0.055)/1.055)^2.4; luminance .2126R+.7152G+.0722B; ratio
(lighter+.05)/(darker+.05). These screenshot sRGB estimates are not a full
color-profile-aware accessibility certification.

All four exceed 4.5:1. Prompt, subject, remaining-question badge and Submit fit;
the keyboard does not cover Submit. AutoFill's separate caption obstruction is
accurately retained. Remaining five captures match the log's dismissed keyboard,
Today3/12, resumed blank question, ungraded sample and blank default relaunch.
No visible secrets or personal account data; EXIF contains colorspace/dimensions.

Result: scoped visual/artifact QA clear. Spoken VoiceOver, reading, landscape,
full touch-target audit, live behavior and whole-route parity remain unverified.
