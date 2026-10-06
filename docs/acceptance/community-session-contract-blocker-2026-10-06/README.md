# Community session production dependency, 2026-10-06

This packet records the production authorization dependency for COMMUNITY-009 and COMMUNITY-010, supporting COMMUNITY-013 through COMMUNITY-017. The coordinator foundation exists, but production authentication is not routed through it. Other native Community functionality remains unfinished. This document changes no inventory verdicts and approves no exclusions.

## Evidence boundaries

Research inspected primary Discourse source pinned to `9794002b7fe95cfd9d8793e25bec62b095b236dc`. WaniKani Community's deployed version and configuration are unknown. This is source-first static evidence, not Computer Use or manual Simulator evidence.

No live credential probe, grant, client registration, revocation, or account mutation occurred in this work. No production grant or callback registration is authorized. This packet adds no website screenshots, manual interaction results, appearance checks, or accessibility credit.

## Identity does not prove write access

The inspected contracts do not establish a server-authoritative, machine-readable scope response bound to the presented User API Key:

| Candidate | What the pinned source establishes | Limitation |
| --- | --- | --- |
| `GET /session/current.json` with `User-Api-Key` | Returns `current_user.id` for an accepted credential. [Controller](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/app/controllers/session_controller.rb). | Identity only, not write-scope proof. |
| `GET /session/scopes.json` | Uses the admin `Api-Key` path and its scopes. [Controller](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/app/controllers/session_controller.rb). | Not User API Key introspection. Do not substitute admin credentials. |
| `GET /u/:username.json` | Lists key metadata and localized scope descriptions. [Serializer](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/app/serializers/user_serializer.rb). | No reliable binding to the presented key; translated labels are not scope identifiers. |
| `GET /user-api-key-client?client_id=...` | Reports whether a client with a redirect exists. [Controller](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/app/controllers/user_api_key_clients_controller.rb). | No identity or key-scope payload. |

Both `read` and `write` allow GET requests; `session_info` also permits the current-session request. Identity success cannot distinguish these authorities. [Scope model](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/app/models/user_api_key_scope.rb).

The inspected [routes](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/config/routes.rb) do not establish the required current-key scope contract. This is the specific production dependency, not a finding that every Community item is blocked. Requested scopes, application names, nonempty credentials, and topic permissions cannot replace that contract.

The site must also permit the client, requested scopes, user group, and exact callback. Existing app URL handling does not establish site approval. Grant approval can replace prior keys for the same user/client. These operations must not be tested on the owner's account. [Authorization controller](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/app/controllers/user_api_keys_controller.rb), [site settings](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/config/site_settings.yml).

## Callback encoding and automated result

Corrected raw-file references are [controller lines 112–118](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/app/controllers/user_api_keys_controller.rb#L112-L118) for `Base64.encode64` and [lines 128–134](https://github.com/discourse/discourse/blob/9794002b7fe95cfd9d8793e25bec62b095b236dc/app/controllers/user_api_keys_controller.rb#L128-L134) for query escaping and redirect construction. Earlier normalized-text line numbers were not raw source line numbers.

Integrated callback commit `9e5067c4` retains the 16,384-byte raw-payload bound, removes CR/LF only, and then decodes Base64 strictly. Its parameterized regression accepts wrapped valid ciphertext and rejects an unexpected character before verification or save.

The integrator reported this strict runtime result:

| Field | Result |
| --- | --- |
| Run | `.local/project-ops/profile-coherence-green-20261006.xcresult`, matching `.log` |
| Finished | `2026-10-06T16:11:00.420Z` |
| Methods / executions | 20 / 27 |
| Failures / skipped / expected failures | 0 / 0 / 0 |
| Composition | 15 coordinator methods, including the two wrapped-valid/malformed-character parameter cases; 3 catalog methods; 2 profile methods |

This packet credits only the callback/coordinator seam. That run's AppContainer source `0ad18b40a8d25a355999bff903ce5669d3cb2c32` was superseded by guard source `9376dc785adb303d18fab9229629ef123e83a5a3`; it does not certify the current root integration, catalog/profile behavior, or comprehensive fixture isolation. The run identifier and counts are integrator-reported evidence, not a new worker execution or independent result-bundle inspection.

## Required root follow-up

- Establish a supported, key-bound scope contract and site-approved client/callback requirements before supplying production adapters. Keep production write actions signed out meanwhile.
- Inject identity, scope verification, crypto, and session-store dependencies explicitly. Preserve fixture factories with deterministic recorders and deny-all external transport; never construct production dependencies in fixture mode.
- Bind one coordinator to the root account generation. Invalidate and drain authorization before account replacement, retain failed-cleanup gates across relaunch, and recheck generation and current authority at mutation dispatch. A ViewModel permission flag is not dispatch authority.
- After those dependencies are resolved safely, verify the routed flow with fixtures, read-only Helium observation, manual Simulator interaction, visual comparison, appearances, Dynamic Type, and accessibility. Do not perform a live grant or mutation to obtain evidence.

## Technical Analysis

- Problem: the available identity response does not prove the current User API Key's write scope, and callback approval remains unestablished.
- Solution: preserve the fail-closed production boundary and record the exact dependency separately from the tested callback encoding correction. This evidence-only change enables no production authentication or writes.
