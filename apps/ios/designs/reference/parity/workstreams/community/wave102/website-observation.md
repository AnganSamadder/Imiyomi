# Community Wave 102 Helium observation

- Observation date: 2026-09-01, approximately 03:14–03:20 EDT
- Browser: Helium, Incognito, controlled through Computer Use
- Session: public and signed out
- Viewports: 665 × 857 and the minimum practical 561 × 857 window
- Appearance/capture context: website light appearance in a narrow desktop window;
  no mobile-device emulation
- Inventory scope: `COMMUNITY-001`–`COMMUNITY-039`
- App commit audited separately: `78593e36e570eb75f4ae450520f757c67e83c25b`

No sign-in, credential entry, cookie inspection, account lookup, live write, or
external fallback occurred. Reply was opened only far enough to observe the
signed-out gate; no field was focused or changed.

## Rendered route observations

| Official route | IDs | Rendered contract | Evidence |
|---|---|---|---|
| `https://community.wanikani.com/` | 001, 002, 003, 021, 022 | Header with WaniKani Community identity, Log In, search/menu controls, signed-out WaniKani banner, Categories/Latest/Top tabs, category hierarchy and descriptions, subcategory links, new-topics-per-week values, and Latest preview rows. | `website/COMMUNITY-001-002-003-021-022__website__signed-out-categories-home__helium__2026-09-01.jpeg` |
| `https://community.wanikani.com/categories` | 002, 022 | Dedicated category hierarchy with category descriptions, subcategories, topic activity, and latest-topic summaries. | `website/COMMUNITY-002-022__website__signed-out-categories__helium__2026-09-01.jpeg` |
| `https://community.wanikani.com/latest` | 001, 003, 021, 025 | “All latest topics” table. Rows prioritize title, excerpt, category, posters, replies, and activity; Replies and Activity are sortable. | `website/COMMUNITY-001-003-021-025__website__signed-out-latest__helium__2026-09-01.jpeg` |
| `https://community.wanikani.com/top` | 004, 023 | “All top topics,” default Year period, explicit `SEP 1, 2025 – SEP 1, 2026` range, and period choices All time, Year, Quarter, Month, Week, Today. | `website/COMMUNITY-004-023__website__signed-out-top-year__helium__2026-09-01.jpeg` |
| Search popup from public header | 005, 010, 024, 038 | Public query field, Open advanced search, Search button, and signed-in-only `@me` affordance explanation. | `website/COMMUNITY-005-010-024-038__website__signed-out-search-entry__helium__2026-09-01.jpeg` |
| `https://community.wanikani.com/search?expanded=true` | 005, 024, 038 | Scopes Posts, Categories, Users. Category, first-post/pinned/wiki/image/title-only, open/closed/public/archived/zero-reply/single-user/solved/unsolved, author, before/after date, posts/views ranges, and six sort controls are visible. | `website/COMMUNITY-005-024-038__website__signed-out-advanced-search__helium__2026-09-01.jpeg` |
| Public search for `kanji` | 005, 021, 024, 038 | Post results preserve query emphasis, author, topic, category, date, excerpt, and `50+` result count. Categories returns one Kanji result; Users returns 20 results. | `website/COMMUNITY-005-021-024-038__website__signed-out-search-results-kanji__helium__2026-09-01.jpeg`, `website/COMMUNITY-005-038__website__signed-out-category-search-kanji__helium__2026-09-01.jpeg`, `website/COMMUNITY-005-038__website__signed-out-user-search-kanji__helium__2026-09-01.jpeg` |
| Public search for `wkparity-no-result-20260901-zqxj` | 019, 039 | “No results found.” followed by a site-provided Google-search fallback with query field and Google button. Google was not opened. | `website/COMMUNITY-019-039__website__signed-out-search-zero-google-fallback__helium__2026-09-01.jpeg` |
| `https://community.wanikani.com/t/welcome-to-the-wanikani-community-please-read-this-first-%E2%9C%A8/8` | 006, 007, 010, 021, 033, 035, 037 | Topic title, author/date/edit history, image, paragraphs, headings, lists, links, spoiler/details example, reactions, signed-out Like, copy-link, views/links, Reply, and Related topics. | `website/COMMUNITY-006-007-010-021-033-035-037__website__signed-out-topic-detail__helium__2026-09-01.jpeg` |
| Reply on the public topic | 009–017, 027–032 where applicable | Reply redirects to `https://www.wanikani.com/login` with “You need to sign in or sign up before continuing,” email/password, Keep me logged in, and Login. No input or submission occurred. | `website/COMMUNITY-009-010-011-013-014-015-016-017-027-028-029-030-031-032__website__signed-out-mutation-login-gate__helium__2026-09-01.jpeg` |
| `https://community.wanikani.com/c/japanese-language/11` | 002, 021, 022, 025 | “Latest topics in Japanese Language,” parent/subcategory filters, Latest/Top, pinned About row, excerpts, categories, posters, replies, activity. Scrolling dynamically appended rows without an explicit Load more button. | `website/COMMUNITY-002-021-022-025__website__signed-out-parent-category-feed__helium__2026-09-01.jpeg`, `website/COMMUNITY-008-025__website__signed-out-category-feed-scrolled__helium__2026-09-01.jpeg` |
| `https://community.wanikani.com/t/the-00-streak-challenge/29505/8093` | 006, 008, 025, 026, 033, 035, 037 | Deep-linked long topic with skip-to-last/skip-to-top, category and engagement metrics, participant/read-time summary, `7961 / 7961`, Load more posts above, adjacent posts, parent-reply loader, reactions, signed-out Like, copy link, auto-close notice, and Related topics. | `website/COMMUNITY-006-008-025-026-033-035-037__website__signed-out-long-topic-deep-link__helium__2026-09-01.jpeg` |
| Top Replies on the long topic | 006, 008, 026, 033, 035, 037 | Moves to `/2`, shows `2 / 98`, “Viewing this topic top replies,” Show all, Load more posts below, and ranked rich posts. | `website/COMMUNITY-006-008-026-033-035-037__website__signed-out-top-replies__helium__2026-09-01.jpeg` |
| `https://community.wanikani.com/t/wk-parity-no-such-topic/999999999` | 011, 019, 020, 036 | “Oops! That page doesn’t exist, is private, or requires you to log in,” Home and Log In, search, Popular topics, and Recent topics. | `website/COMMUNITY-011-019-020-036__website__signed-out-missing-or-private-topic__helium__2026-09-01.jpeg` |

## Responsive observation

At 561 × 857, the site hid the WaniKani Community wordmark while retaining the
pictorial mark, Log In, and menu. Search controls stacked vertically, advanced
filters became full-width, and two-column fields became one column. No horizontal
clipping appeared in the visible content.

Evidence:

- `website/COMMUNITY-005-024-038__website__signed-out-advanced-search-narrow__helium__2026-09-01.jpeg`
- `website/COMMUNITY-005-024-038__website__signed-out-advanced-search-minimum-width__helium__2026-09-01.jpeg`

## Blocked live observations

These states cannot be safely rendered on the owner’s live account under the
zero-mutation rule. They require deterministic native fixtures and request-contract
evidence, and must be labeled “fixture-verified; live mutation intentionally not
performed” if verified:

- authorization callback and authenticated Community session;
- reply submission, Like/Unlike, Bookmark/Remove Bookmark;
- topic creation, post editing, and topic metadata editing;
- pending, accepted, rejected, ambiguous, fail-once, retry, and idempotent write results;
- permission failures that require a private or removed resource;
- induced offline, timeout, malformed response, 5xx, and 429 states;
- transient loading states too short to capture reliably from the live site.

The Google fallback is public but external. Its Continue action was intentionally
not exercised; only the rendered pre-action control was observed.

## Screenshot integrity

SHA-256 values are recorded in `website/SHA256SUMS`. Every image contains only
public, signed-out Community content. No private identity, account data, token, or
credential is present.

## Technical Analysis

- **Problem**: Prior Community evidence did not include a fresh rendered audit of
  the official signed-out routes, and earlier native search modeling deliberately
  omitted official values that had not yet been observed.
- **Solution**: Observed public Community routes and representative states in
  Helium through Computer Use, captured non-sensitive route-mapped screenshots,
  recorded responsive and safety boundaries, and preserved the newly proven
  labels and behaviors for implementation acceptance.
