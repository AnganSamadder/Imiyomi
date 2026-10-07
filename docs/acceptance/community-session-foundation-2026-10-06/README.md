# Community authorization foundation

COMMUNITY-009/010 remain partial. The new coordinator and ViewModel are injected building blocks, not routed native authentication. Production Community write authority remains disabled. No browser grant, credential entry, owner-account verification or revocation occurred.

## Official website observation

October 6, 2026, approximately 11:50–11:52 EDT. Root used Computer Use in Helium Incognito at https://community.wanikani.com/. The rendered signed-out page had a white Community header, blue Log In button, Search and Navigation controls, a promotional banner, category selector, Categories/Latest/Top navigation, and two columns for categories and recent topics. Category rows carried descriptions, subcategory links and weekly topic counts. Topic rows carried title, category, replies and latest activity. Public information only; no authenticated session prerequisite.

Root clicked Log In once and observed https://www.wanikani.com/login. The centered form below the crabigator illustration showed a sign-in-required alert, empty Email and Password fields, unchecked Keep me logged in, Login, Sign up, Forgot your password?, Return to landing page and Resend confirmation instructions. Public placeholder text was not an entered credential. No field or checkbox changed and Login was not submitted.

Both rendered pages and screenshots were inspected inline. The documented native Computer Use API has no durable screenshot export, so this URL/time/structure observation is retained. This desktop-width observation does not establish responsive layout, authenticated Community behavior or the separate native-app authorization grant page.

## Implemented boundary and acceptance checks

Product commits `3e7b5b80` and `85110bdc` add an actor coordinator and a feature-local ViewModel. Every credential store, verifier, revoker and payload decryptor is injected; neither component defaults to production services. Tests use synthetic in-memory adapters only.

The checks require a correlated one-use callback, matching nonce, server-verified write scope before authority, successful persistence, no activation after cancellation, and local sign-out that drains pending verification/save before clearing. Sign-out callers must share one deletion outcome. A deletion already started by cancellation or revocation must not run twice. Failed cleanup retains failure and prevents restoration of the uncleared credential. Local sign-out must not dispatch server revocation.

Independent code review found and then confirmed the repair of a real sign-out race. The original busy guard returned without clearing while authorization could later activate. The repair invalidates authority before suspension, drains the operation and returns an explicit removal outcome. Additional held-delete tests were integrated as `73105d32`.

## Focused automated evidence

Results below are automated Swift Testing execution, not manual Simulator interaction. All logs, complete summaries and test trees were read. Retained local result paths are ignored; raw diagnostics are not committed.

| Result | Source and execution | Exact outcome |
| --- | --- | --- |
| `.local/project-ops/community-session-focused-20261006.xcresult` | Coordinator/VM at `85110bdc`, project source registration pending commit; WaniKani-StrictFixtureAudit, iPhone 17 / iOS 26.0.1, owned device67109; isolated namespace community-session-focused-20261006 | Exit0, Passed,14 methods/15 parameterized executions,0 failed/skipped/expected; finished15:53:36.185 UTC. The requested individual admission selector did not match, so no strict-host execution is credited from this run. |
| `.local/project-ops/review-boundary-community-20261006.xcresult` | Product through `d61ff4ce`, header/source registration subsequently committed `b67530ae`; same strict target/device, namespace review-boundary-community-20261006, parallel testing disabled | Exit0, Passed,27 methods/32 executions,0 failed/skipped/expected; finished15:56:06.488 UTC. Includes14 coordinator,2 ViewModel,6 Review counter/transition methods and5 existing admission methods. The actual fixture-host admission check passed. |

The second run's coordinator methods include six parameterized held-delete cases for joined sign-out and existing cancellation/revocation cleanup, covering both successful and failed deletion. These test-only scheduling cases require iOS26. Production code retains the app's iOS17 contract; older-OS execution remains unverified.

## Remaining gates

There is no new routed screen or manual native authorization result in this packet. Light, Dark, Dynamic Type and spoken VoiceOver remain unverified for the proposed authorization UI. This foundation needs site-supported browser/crypto/callback adapters, server authority verification, account-generation-bound routing and mutation dispatch, durable failed-cleanup protection across relaunch, and native session-state presentation before production integration. The coordinator's in-memory cleanup gate is not a durable revocation journal.

Official Discourse protocol/source inspection supplements, but does not replace, the rendered observations: https://meta.discourse.org/t/user-api-keys-specification/48536 and https://github.com/discourse/discourse/blob/main/app/models/user_api_key_client.rb. No protocol permission is inferred from a requested scope or nonempty credential. No full Community parity or approved exclusion is claimed.

## Technical Analysis

The coordinator makes authorization correlation and cleanup races executable without constructing production dependencies. Held verification, save and delete adapters expose the precise unsafe boundaries. Passing these focused tests proves the injected lifecycle behavior, not native UI integration or live authorization. Those remain incomplete.
