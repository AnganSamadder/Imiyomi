# Wave 95 Community rendered audit

Date: 2026-08-31, approximately 21:24–21:30 America/New_York

App baseline: merge of `c8006d6f` into `parity/community-wave93`

Browser: Helium Incognito, signed out, 594 × 820 viewport

Method: Computer Use against rendered public pages. No source-only substitute and no web search.

## Safety boundary

The browser stayed signed out. I did not activate Log In, Reply, Like, Bookmark,
copy/share, Google fallback, topic creation, editing, or any other write/session
control. No owner account values, cookies, credentials, or private pages were
read or retained. Mutation-dependent states remain fixture-only and are not
called live-verified.

## Rendered observations

| Surface | Final URL | Durable evidence | Visible behavior |
|---|---|---|---|
| Latest | `https://community.wanikani.com/latest` | `website/COMMUNITY-001-003-021-025-037__website__signed-out-latest__helium__2026-08-31.jpeg` | Dense single-column topic rows; title, reply count, category, latest-poster identity, activity age; pinned welcome row carries an excerpt. |
| Categories | `https://community.wanikani.com/categories` | `website/COMMUNITY-002-022__website__signed-out-categories__helium__2026-08-31.jpeg` | Parent headings, nested subcategory links, recent topics, total count, weekly activity. |
| Top | `https://community.wanikani.com/top` | `website/COMMUNITY-004-023__website__signed-out-top-year__helium__2026-08-31.jpeg` | Default visible period is Year with an exact date range; topic rows retain the Latest hierarchy. |
| Search | `https://community.wanikani.com/search?q=kanji` | `website/COMMUNITY-005-024-038__website__signed-out-search-kanji__helium__2026-08-31.jpeg` | `50+ results`, retained query, Topics/posts scope, Relevance sort, Advanced filters, emphasized terms, author/category/date/excerpt. |
| Topic | `https://community.wanikani.com/t/srs-algorithm-change/75579` | `website/COMMUNITY-006-007-010-021-026-033-034-035-037__website__signed-out-topic-detail__helium__2026-08-31.jpeg` | Title/category/subcategory, views, `1 / 6` progress, author/date/post body, solved answer, reactions, reply relationships, copy-link controls, signed-out like labels, Reply, related topics, skip-to-last/top links. |
| Zero search | `https://community.wanikani.com/search?q=wkparityzerostate20260831` | `website/COMMUNITY-019-039__website__signed-out-zero-search__helium__2026-08-31.jpeg` | Retained query, `No results found.`, editable Google fallback query and Google action. Google was not activated. |

The first attempted historical welcome URL returned the official public
not-found page. It was not preserved as parity evidence; the current public
topic above replaced it.

## Per-ID acceptance and current-head audit

`Observed` means the listed public rendered surface was inspected. `Blocked`
means the official state cannot safely be produced under the no-live-mutation
rule. The native findings below come from feature-local static inspection only;
this lane did not run Simulator or Xcode.

| ID | Official rendered acceptance | Current native finding and remaining proof |
|---|---|---|
| `COMMUNITY-001` | Observed Latest: dense navigable topic list with public metadata. | Implemented native public feed/detail routing; final density, scrolling, avatars, appearance and VoiceOver comparison remain. |
| `COMMUNITY-002` | Observed Categories hierarchy, subcategories, recent topics, totals and weekly activity. | Native parent/subcategory catalog exists; complete rendered count/hierarchy comparison and manual restoration remain. |
| `COMMUNITY-003` | Observed Latest label, ordering and row hierarchy. | Native Latest exists; website is materially denser, so manual viewport comparison remains required. |
| `COMMUNITY-004` | Observed Top default Year and exact date range. | Six native periods exist; production/manual final comparison remains. |
| `COMMUNITY-005` | Observed populated search with retained query, count, scope, sort, filters and emphasized terms. | Native query/results exist; Relevance and full Advanced-filter parity remain missing. |
| `COMMUNITY-006` | Observed title, hierarchy, progress, posts, Reply and related topics. | Native detail exists; long-topic scrolling, anchors and complete metadata still need manual comparison. |
| `COMMUNITY-007` | Observed paragraphs, solved callout, reply relationship and reaction presentation. | Native semantic renderer supports bounded rich content; broader rendered-content and media parity remain partial. |
| `COMMUNITY-008` | Latest and topic streams observed, but a loading-more transition was not safely captured. | Native list/post pagination exists; retained failures, cancellation and relaunch still need manual proof. |
| `COMMUNITY-009` | Signed-out public session observed. Login/session setup deliberately not activated. | Native separate Community session boundary exists; authorization remains fixture-only and unverified live by design. |
| `COMMUNITY-010` | Observed signed-out public browsing, Log In affordance and protected like wording. | Native signed-out reads and protected-action gating exist; final manual dismissal/navigation remains. |
| `COMMUNITY-011` | Official permission failure unavailable without a protected destination/session. | Native fixture permission states exist; manual retry/recovery remains. |
| `COMMUNITY-012` | Official 429 unavailable without inducing server behavior. | Durable native cooldown/retry exists; manual persisted retry/relaunch remains. |
| `COMMUNITY-013` | Reply control observed only before action; composer not opened. | Native fixture reply composition exists; all live submission is prohibited and production authorization remains signed out. |
| `COMMUNITY-014` | Signed-out Like affordance and reaction count observed; never activated. | Native fixture Like/Unlike exists; mutation outcomes require fixture/manual proof only. |
| `COMMUNITY-015` | Bookmark state was not exposed signed out and no account action was attempted. | Native fixture Bookmark/Unbookmark exists; official mutation state is blocked. |
| `COMMUNITY-016` | Topic creation composer not opened because it requires session/write context. | Native fixture creator exists; keyboard, restoration and appearance manual proof remain. |
| `COMMUNITY-017` | Edit controls were not sought or activated. | Native fixture post/topic editors exist; permission, keyboard and relaunch proof remain. |
| `COMMUNITY-018` | Ordinary page loading occurred, but no durable official loading transient was captured. | Held native loading fixtures exist; manual visual proof remains. |
| `COMMUNITY-019` | Observed exact zero-result Search; other empty feeds/categories remain unavailable. | Native empty list/category/search states exist; final manual comparison remains. |
| `COMMUNITY-020` | Official offline/503/429 states intentionally not induced. | Native typed retained-content and retry states exist; manual retry/relaunch remains. |
| `COMMUNITY-021` | Observed row title, excerpt where supplied, reply/category/poster/activity metadata and compact density. | Native model preserves richer metadata, but controlled avatars and density comparison remain. |
| `COMMUNITY-022` | Observed parent/subcategory structure and activity summaries. | Native nested routing/restoration exists; final manual hierarchy comparison remains. |
| `COMMUNITY-023` | Observed Top Year label and exact rolling date range. | Native six-period selector exists; final production/manual proof remains. |
| `COMMUNITY-024` | Observed Topics/posts, Relevance, Advanced filters and emphasized matches. | Native has three typed scopes and emphasis; Relevance/Advanced filter controls remain a functional gap. |
| `COMMUNITY-025` | Latest list observed; incremental transition was not captured. | Native deterministic pagination exists; production cancellation/retry and density proof remain. |
| `COMMUNITY-026` | Observed post progress, skip-to-last/top and exact post links; no incremental transition activated. | Native exact-post paging exists; anchors, relaunch and failure states remain partial. |
| `COMMUNITY-027` | Official authorization flow not entered. | Native review/cancel boundary exists; live grant intentionally blocked, fixture/manual proof remains. |
| `COMMUNITY-028` | Expiry, revocation and sign-out require an authenticated session and were not observed. | Native injected states/local cleanup exist; live revocation intentionally blocked. |
| `COMMUNITY-029` | Unlike unavailable signed out without first mutating Like. | Native inverse fixture state/request contract exists; live verification prohibited. |
| `COMMUNITY-030` | Unbookmark unavailable signed out without first mutating Bookmark. | Native inverse fixture state/request contract exists; live verification prohibited. |
| `COMMUNITY-031` | Topic metadata editor unavailable without ownership/session; not opened. | Native fixture title/category editor exists; executed tests and manual keyboard proof remain. |
| `COMMUNITY-032` | Composer validation, cancellation and relaunch cannot be observed without opening write surfaces. | Native fixture lifecycle exists; manual interruption/relaunch proof remains. |
| `COMMUNITY-033` | Observed solved/top answer, parent-reply links, skip navigation and related topics. | Native Top Replies, related links and exact-post navigation exist; parent/quote jumps and relaunch persistence remain. |
| `COMMUNITY-034` | Observed copy-link buttons but did not activate clipboard/share/external destinations. | Native canonical copy/share and confirmation policy exists; manual cancel/result proof remains. |
| `COMMUNITY-035` | Observed ordinary text, solved callout and reply structure; this topic did not expose representative code/media/quote markup. | Native bounded renderer exists; representative official rich-content breadth and manual comparison remain. |
| `COMMUNITY-036` | Official malformed/offline/stale states intentionally not induced. | Native recovery is implemented/test-backed; search/detail stale snapshots and accessibility remain. |
| `COMMUNITY-037` | Observed category/subcategory, solved status, author/date, views, replies, reactions and progress. | Native status metadata exists; reaction detail, avatars, timeline and VoiceOver remain. |
| `COMMUNITY-038` | Observed Topics/posts scope, 50+, Relevance and Advanced filters; signed-out user destinations were not opened. | Native typed Topics/posts, Categories and Users results exist; missing Relevance/Advanced controls remain explicit. |
| `COMMUNITY-039` | Observed exact no-result copy, retained query and Google fallback; Google was not activated. | Native site-constrained confirmation-gated fallback exists; final VoiceOver and destination activation remain intentionally unverified. |

## Bounded product decision

No product change was made. Fresh rendered evidence confirms two meaningful
gaps—official Search exposes Relevance sorting and Advanced filters—but either
change crosses the bounded local presentation surface into search contracts,
repository requests, fixtures and root composition. A label-only imitation
would be false parity. The safe next slice is a separately owned end-to-end
advanced-search contract, followed by manual Simulator verification.

## Static checks and verdict

- All `COMMUNITY-001` through `COMMUNITY-039` appear exactly once in the audit table.
- The current native implementation was inspected in Community-owned views,
  view models, support contracts, networking contracts and direct tests.
- No Xcode, Simulator, network client, production credential store, or live
  Community session was used by the native audit.
- Verdict: every row remains `partial` or `blocked-verification`; this evidence
  does not advance any row to verified.
