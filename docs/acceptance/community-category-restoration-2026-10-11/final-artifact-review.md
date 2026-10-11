# Category restoration — final candidate artifact/UX QA

2026-10-11. Product `094f45b808d4303d2b11f29ace9128e2b8f65f08` confirmed as reviewed tree HEAD. Evidence directory: `docs/acceptance/community-category-restoration-2026-10-11` in `/Users/angansamadder/Code/wanikani-mobile-publishing/.worktrees/community-spoiler-integrated-20261011`.

Scoped clear for 11 new original PNGs numbered 05–15. Every image was inspected at original resolution. No source review, prior 00–04 re-review, original spoiler packet re-review, UI interaction, build/test execution, website activity or push was performed. Applied code-review evidence discipline; this review reports pixels, not an independent reproduction of the root operator's manual actions.

## Findings

| Capture | Visible result |
|---|---|
| COMMUNITY-037-05, Light/default | Topic 3 header, 1 server-ranked post, Japanese Language and Solved visible; category fits beside Solved. |
| COMMUNITY-037-06, Light/default | All-post header shows 2 of 2 posts and the same category, counts and metadata. |
| COMMUNITY-037-07, Dark/default | Top Replies header retains category; text remains legible and within its card. |
| COMMUNITY-037-08, Dark/Accessibility Medium | Scrolled control viewport: category is above the visible area, not evidence of missing metadata. Copy/Share stack vertically; permission text wraps; Show Top Replies and post 1 header fit. Top date text is cut at the scroll viewport boundary, not internally truncated. |
| COMMUNITY-037-09, Dark/Accessibility Medium | Relaunched all-post header visibly retains Japanese Language and 2/2 count. Solved moves onto its own line; created date wraps cleanly. |
| COMMUNITY-037-10, Light/Accessibility Medium | Same category and 2/2 header layout in Light. No category/title truncation. |
| COMMUNITY-037-11, Light/Accessibility Medium | Top Replies count becomes 1 server-ranked post while category remains; metadata hierarchy matches 09/10. |
| COMMUNITY-033-12, Light/default | Synthetic hidden native destination is a native Topic view. Its fixture navigation topic intentionally has no category; no stale Japanese Language label leaks into it. Title wraps over two lines without clipping. |
| COMMUNITY-033-13, Light/default | Back-result capture shows topic 3, category, 2/2 count, Solved, 1,611 views and 7 likes. |
| COMMUNITY-033-14, Light/default | Done/reopen-result capture shows the same category and all-post metadata. |
| COMMUNITY-037-15, Light/default | All-post relaunch-result capture retains category and matching metadata. |

Japanese Language is visibly present in all nine captures where the relevant header is in scope. The two exceptions are correct: 08 is scrolled below it; 12 is a different, intentionally uncategorized native fixture topic. Visible filter counts agree with their captured states. Screenshots alone do not prove the navigation taps or process reconstruction; those require the root's manual log.

No new privacy exposure or obvious internal clipping was found. All author handles/body text visible are synthetic fixture content. PNGs are 1206×2622 fully opaque RGBA; metadata contains sRGB and EXIF ColorSpace=1/dimensions, with no location/account metadata found. Lower neighboring content is sometimes outside the viewport; that is not a finding that the category header clips.

## Technical Analysis and evidence limits

The category layout preserves the label rather than squeezing it at Accessibility Medium: Solved moves below it, date values wrap, and controls stack. The title and category remain readable in the captured Light/Dark default/AXM appearances. This is a bounded visual review, not a measured contrast audit, every-state mode cross-product, or a whole COMMUNITY-006/033/037 pass. No spoken VoiceOver, direct pointer scrolling, landscape, keyboard or live mutation result is certified.

At review time README still contains pending/failed historical checkpoints and no final manual record for 094f45b8. Before publishing final acceptance, append the new manual provenance and exact steps/results while preserving those earlier failures. This documentation gate was sent to root; it is not a newly discovered product defect. The final record must distinguish new capture results from earlier failed candidates, and retain the whole-inventory limitations.

Only this ignored report was authored. Shared product/evidence files are unchanged by this reviewer.
