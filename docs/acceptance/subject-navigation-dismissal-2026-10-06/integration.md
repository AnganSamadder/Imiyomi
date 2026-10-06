# Subject/Search dismissal — root integration

October 6, 2026. Partial; manual root interaction remains pending. [The worker plan](plan.md) preserves its source-only status at 3868650b. [QA's controlled prior failure](../progress-stage-details-manual-2026-10-06/post-lock-supplement.md) remains unchanged: Done visibly returned to Settings, but same-namespace relaunch restored Search room.

Root now sends Done and the sheet binding's interactive nil transition through the same dismissal helper. The binding captures the current account/state/explicit-opening request, not the initial sheet state. A retained stale setter cannot clear a changed route, revoked activation or later identical explicit opening. Successful dismissal retires only that account's navigation record, sets coordinator state and projected state to nil, and hides the modal. Independent query/result/material/study stores and other account bytes are not cleared. No onDisappear, sign-out, suspension, codec or item-identity change.

One independent changed-boundary review found no concrete defect. It explicitly leaves SwiftUI gesture/setter delivery, query-edit, detail/back, identical reopening and relaunch acceptance to manual validation.

## Focused checks

Sole root-owned StrictFixtureAudit run subject-dismissal-final-20261006, October 6, 18:57:35.997–18:58:54.962 UTC. Device 67109B9F-D2FE-42FD-83E0-92AAE86306DD, iPhone 17 / iOS 26.0.1 (23A8464); unique namespace/result, production admission guards and deny-all external transport. Full quiet log and result tree read.

Exit 0: **3 methods / 3 executions pass**, zero failed/skipped/expected failures. One new coordinator lifecycle and both suspension neighbors executed. The separately requested strict-root method selector did not match and receives no execution credit here. Its actual root isolation pass is preserved in the preceding [clock integration](../confirmed-study-clock-contracts-2026-10-06/README.md); AppContainer is unchanged since that 82cc463e boundary. No rerun solely to inflate this count.

Exact [summary](integration-summary.json) and [test tree](integration-tests.json). Local log/result remain under .local/project-ops. Tested source blobs:

- RootAppView.swift: ad633f32c4f319e10bb3286b45e323277b705e4f
- SubjectNavigationRestoration.swift: 6211c1c03aaf70d971e6d5fac7361d20a26ea2b4
- SubjectNavigationDismissalTests.swift: 54fb8e9a26f8b6d5db6c9c0a70434d7d69d48eb0
- project.yml: a93dfa080f4c6f2bc63b490e6f17e3315aa4cf1f

Base 3868650b plus root wiring/registration packaged with this report. XcodeGen regenerated the project. No new QA installation, XCUITest, full suite or final clean build. The next committed Debug build will include both this repair and the admitted study clock.

Supporting inventory: SUBJECT-047, SUBJECT-042, DISCOVERY-SUBJECT-001; prior minimal reproduction also linked SUBJECT-006. No verdict promotion, approved exclusion, live account mutation, push, main or guardrails change.

## Technical Analysis

The defect separated visible dismissal from durable navigation intent. Validated retirement now joins those transitions without treating retained search content as a request to reopen a modal. Coordinator checks pass; only the pending committed-build Done/swipe/relaunch journey can prove the root's actual SwiftUI integration.
