# COMMUNITY-024 Wave 102 implementation log

- Date: 2026-09-01 EDT
- Branch: `parity/community-wave102`
- Rendered authority: `website-observation.md`
- Test-design commit: `04c18368` (`test(ios): specify Community search predicates`)
- Implementation commit: `1fbee8d8` (`feat(ios): add Community advanced predicates`)
- Review-test commit: `148d5f79` (`test(ios): specify Community search review fixes`)
- Review-fix commit: `5d1eefab` (`fix(ios): reconcile Community search controls`)
- Touch-target follow-up: `67c6f4d9` (`fix(ios): size Community add-filter target`)
- Final verdict: `partial`

## Acceptance implemented in source

- “Only return topics/posts” uses the rendered add-token interaction and permits
  any combination of first post, pinned, wiki, includes images, and title-only.
  Tokens remove individually and always persist/compose in official option order.
- “Where topics” offers Any plus open, closed, public, archived, zero replies,
  single user, solved, and unsolved.
- Sort offers Relevance, Latest Post, Most Liked, Most Viewed, Latest Topic, and
  Most Votes.
- The selected predicates and sort produce deterministic Discourse terms in the
  frozen request: `in:*`, `with:images`, `status:*`, and `order:*`.
- Non-default predicates or sort participate in snapshot/retry request identity.
- Existing feature-local persistence stores and restores the new values. Missing
  predicate data defaults to an empty selection, while the earlier scalar format
  migrates to a one-token collection.
- Categories and Users scopes continue to dispatch a plain relevance request while
  retaining the topic/post draft for later restoration.
- Recognized raw `in:`, `with:`, `status:`, and `order:` operators are rejected
  before dispatch with guidance to use the corresponding native control.
- Native SwiftUI add/remove buttons, menus, and Pickers use stable enum identity,
  system text, explicit labels, 44-point remove targets, hints, and identifiers.
- Clear filters remains enabled for a sort-only draft and resets the sort to Relevance.

## Independent review findings and resolution

1. **Scalar predicate mismatch**: the first implementation used one optional
   predicate although Helium showed an add-token selector. It now uses an ordered,
   deduplicated collection with native add/remove interaction.
2. **Raw/native conflicts**: a query could carry an operator that duplicated or
   contradicted a structured control. Recognized operator families now fail local
   validation before repository dispatch.
3. **False disabled state**: Clear filters reset sort but was disabled when sort
   was the only non-default value. Clearability now includes sort state.

## TDD boundary

The focused tests were written and committed before production changes. They cover:

1. the exact rendered labels and query-term mapping;
2. stable Core request composition;
3. repository forwarding without dropping predicates or sort;
4. ViewModel dispatch and feature-local persistence/restoration;
5. legacy missing/scalar persisted-state compatibility;
6. combined predicate ordering and deduplication;
7. duplicate/conflicting raw operator rejection before dispatch;
8. concrete GET query-item composition;
9. frozen retry restoration and cancellation identity for multi-token requests;
10. truthful sort-only clearability.

The RED and GREEN tests were not executed because the serialized Xcode/Simulator
lane remained assigned first to Lessons and then Reviews.
`swiftc -frontend -parse` passed for the Core, feature, and focused test files
before and after implementation. This is syntax evidence only; it is not an
executable RED or GREEN result.

## Change-safety review

Safety facts:

- existing persisted searches with missing or scalar predicates still decode;
- every multi-token request normalizes to one official order without duplicates;
- non-topic scopes ignore topic-only draft filters;
- a non-relevance sort cannot collide with a relevance snapshot/retry identity.

Repository search found all initializers use defaults or labels, so replacing the
scalar label does not shift a positional call. Codable accepts both the previous
`topicPostFilter` scalar key and the new `topicPostFilters` array; raw values for
existing `any` and `relevance` remain unchanged. These safety contracts exist but
remain unexecuted.

## Remaining verification queue

- Run the focused predicate, validation, URL, persistence, retry, cancellation,
  clearability, and legacy-decode tests.
- Run neighboring Community search, persistence, retry, cancellation, and scope tests.
- Manually exercise every new Picker value and submit representative combinations.
- Verify keyboard/focus, clear, retry, interruption/relaunch, and stale-result rejection.
- Validate Light/Default, Dark/Default, Accessibility Medium, and representative VoiceOver.
- Compare the final native controls and result semantics against the preserved Helium evidence.

No network, live account, authentication, Community mutation, Xcode, Simulator,
or push occurred in this implementation slice.

## Technical Analysis

- **Problem**: The first advanced-search implementation modeled a multi-token
  selector as scalar, allowed raw/native operator conflicts, and disabled Clear
  filters for a sort-only draft.
- **Solution**: Added deterministic multi-selection and migration, local operator
  validation, truthful clearability, native add/remove controls, and focused
  request/persistence/retry contracts while retaining the `partial` verdict.
