# Initial-hub category ownership — focused source QA

Scoped source verdict: CLEAR for the pending +11/-1 CommunityHubView.swift delta against root HEAD `90136725`. No actionable defect found. Reviewed source tree: community-spoiler-integrated-20261011. This report is isolated and ignored; no root/shared/product file was edited.

The ordinary hub category child now uses loadCategoriesForInitialHub. If a category transport is active, it joins the existing publication waiter list without superseding or canceling that transport. The MainActor-owned task check and synchronous continuation registration cannot lose a completion between those operations. Existing latest-generation defer clears and resumes the waiters after publication; superseded older generations do not drain them. No new dependency makes category publication wait for hub completion, so there is no introduced cyclic wait.

Canceling the covered hub's joiner does not cancel the metadata-first owner. The continuation may keep the canceled hub child alive until shared category publication; that is finite request-completion retention, not a new polling loop or stored-task cycle. If no category task exists, the helper delegates to the unchanged loader, preserving its cancellation and cooldown behavior. Explicit Categories Retry remains on loadCategories and retains supersession/cancellation authority. The helper does not automatically retry after the joined publication or alter the successful-empty-catalog boundary.

Read the seventh public-seam test and its held-category/held-feed mock behavior. It primes discussion, establishes one metadata read, starts ordinary hub loading, cancels that hub while both transports are held, releases them and asserts catalog publication, unchanged discussion/path and a single category read. Start expectations and cleanup paths are bounded; there is no sleep, scheduler yield or source-text assertion. Read the complete native metadata-first-red05 log, summary and tree: one method failed on the three intended assertions (empty catalog, idle state, two reads instead of one), with zero passes/skips/expected failures. UTC start 12:22:16.341; finish 12:23:17.748. No passing-after outcome was inspected.

Project/generated Swift mode remains 5.0; no explicit strict-concurrency/default-isolation/approachable-concurrency switches were found. No settings migration is proposed. No Xcode, Simulator, Helium, build, test, network, fixture operation, commit or push was performed by this reviewer.

Limits: prior `9c88469e` still failed manual restoration and remains unaccepted. This source verdict does not prove routed SwiftUI startup scheduling, request cancellation latency or same-namespace category restoration. Root must obtain passing-after and manual evidence before acceptance. Unchanged parser, adapter and earlier category QA were not repeated.

## Technical Analysis

- Problem: ordinary covered-hub startup could supersede a metadata-first category read and then cancel the replacement with its own lifecycle.
- Solution reviewed: ordinary startup joins the existing category publication, while explicit Retry keeps its original request ownership.

Code-review and Swift Concurrency skills informed this review.
