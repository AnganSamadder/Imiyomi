# Wave 95 Community Search product follow-up

Date: 2026-08-31

Baseline: merge of root `1fcc5df5` into `parity/community-wave93`

Inventory: `COMMUNITY-005`, `COMMUNITY-024`, `COMMUNITY-038`

## Rendered acceptance

The admitted signed-out Helium evidence at
`website/COMMUNITY-005-024-038__website__signed-out-search-kanji__helium__2026-08-31.jpeg`
shows Search query/results, `Topics/posts`, `50+ results`, a primary `Relevance`
sort control, and a separate `Advanced filters` control. No browser action was
performed in this follow-up.

## Current-head reconciliation

The merged root already contained the substantive advanced-search implementation:

- category, author, before/after date, post-count and view-count fields;
- local validation and normalized deterministic query composition;
- typed scope and Relevance sort in `CommunityAdvancedSearchRequest`;
- GET-only production dispatch and a hermetic request recorder;
- draft persistence/restoration;
- stale-request rejection, failure/retry with a frozen request, and list-pagination reset;
- exact-result family rendering and emphasized matches.

The initial follow-up corrected the disabled sort control but overstated parity:
it exposed Sort and Advanced controls for Categories and Users, composed
Topics/posts-only filters into those requests, and placed the primary Search action
after the expanded form. The review correction below closes those source-backed
scope and hierarchy gaps without changing the retained Topics/posts draft.

## Native correction

- `CommunitySearchSort` now has stable `CaseIterable` presentation order. Only
  `Relevance` is exposed because it is the only rendered official value admitted
  by current evidence; no unobserved sort option was invented.
- The ViewModel now accepts an explicit sort selection, clears stale validation,
  and serializes the updated draft through the existing ordered persistence path.
- The primary Search action now follows the query and scope controls. For
  Topics/posts, Advanced follows Search, expanded fields follow Advanced, and Sort
  follows the fields. This keeps the submit boundary reachable without traversing
  the optional form.
- Sort and Advanced controls render only for Topics/posts. Categories and Users
  dispatch normalized plain queries even while a Topics/posts draft is retained.
  Returning to Topics/posts restores and validates that draft.
- A failed Categories or Users retry freezes and restores its submitted plain query
  and scope without replacing the retained Topics/posts draft with empty filters.
- Existing advanced filters remain read-only GET inputs. Community authentication
  and all mutation boundaries are unchanged.

This is a deliberate native adaptation: native SwiftUI controls preserve the
official query → scope → Search → Advanced → filters → Sort priority while allowing
Dynamic Type and VoiceOver to use standard controls. With one observed sort value,
the Topics/posts menu contains one honest choice; additional values require fresh
rendered evidence plus request-contract verification.

## Focused automated evidence

Focused ViewModel/contract tests cover a nondefault Topics/posts author filter,
Categories and Users scope transitions, plain non-topic request composition despite
an invalid retained topic draft, fail-once non-topic retry, restoration of that
draft on returning to Topics/posts, and feed-pagination reset when Search takes
ownership. The one-case Relevance-to-Relevance setter call was removed because it
did not prove a meaningful transition.

Existing neighboring tests already cover:

- stable GET query-item composition;
- invalid filter rejection before repository dispatch;
- cancellation of an older filtered response;
- retry using the frozen failed request despite draft edits;
- persistence/restoration without implicit dispatch;
- fixture recorder allow/deny contracts.

The new and neighboring tests were not executed because manual QA held the Xcode
lease. Swift frontend parse passed for the changed production and test files;
this is syntax evidence only.

## Remaining verification gates

`COMMUNITY-005`, `COMMUNITY-024`, and `COMMUNITY-038` remain partial until manual
Simulator QA exercises:

- Relevance menu focus/selection and Advanced filters expand/collapse;
- valid category/author/date/post/view combinations and clear behavior;
- invalid input correction, offline/server/rate-limit retry, and cancellation;
- result navigation, Back restoration, relaunch restoration, and keyboard focus;
- Light/Default, Dark/Default, Accessibility Medium, representative VoiceOver,
  and compact/landscape scrolling;
- sequential comparison against the admitted website capture.

No live Community mutation, session creation, credential read, browser action,
Simulator action, Xcode job, canonical verdict change, or push occurred.
