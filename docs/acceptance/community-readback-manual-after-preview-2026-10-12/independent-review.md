# Community accepted-readback final review

Scoped clear for the protected PR proposal. I found no demonstrated source, contract, or pixel defect that blocks the fixture-only COMMUNITY-017 plain-body accepted-readback slice. This is not full COMMUNITY-017, COMMUNITY-041, authenticated editing, or broad Community route acceptance. Full native WaniKani parity remains the active goal.

Reviewed exact HEAD `0baecd21c059b3f44766bfd959670feb2c0f15c4` in isolated branch `audit/community-readback-final-20261012`. Material source comparison was `e7c41d794c7f649f4b860c7d1c336ce43fdb2c05..214a8f735004eb5be93a137cf505bb5a97a4a62f`. The newer HEAD adds evidence, not a different product implementation.

## Findings and safety facts

No actionable defects found. The two required safety facts hold within the admitted fixture graph.

- Only Topic1003/Post1 can receive the projected edit. `CommunityEditingReadbackAdmission.swift:10` rejects duplicate, nonfixture, incompatible-scenario, read-script, and spoiler selections; lines36–40 define the one post and deny metadata editing. `RootAppRuntime.swift:1794` rejects readback before production construction, and line1893 validates selection before fixture stores. `AppContainer.swift:2837` decorates only the admitted local read repository and uses the same editing recorder as the writer at line2936. `CommunityHubView.swift:2098` requires the current topic leaf and current post membership for edit capability and the receipt; lines2114–2129 guard direct editor presentation. A reused Post1 in Topic1004 does not gain permission, changed content, or a false receipt.
- Readback does not submit another edit. `CommunityEditingFixtureReadback.swift:21` filters by topic before reading the ledger, checks each accepted predecessor and post identity at lines24–43, and escapes raw text at lines48–57. This is literal plain text, not server cooking. `CommunityEditingContracts.swift:407` rejects corrupt or invalid accepted snapshots instead of treating a partial ledger as an empty successful read. `CommunityHubView.swift:2139` accepts dismissal refresh only for the unchanged complete presentation path, a closed editor, and matching accepted attempt/result. Lines2154–2157 supersede prior reads and use the existing read loader, not the writer. Navigation changes revoke requests at line1710; topic publication checks generations at lines4010,4046,4091. The sheet captures its path and invokes refresh on dismissal at lines6097–6107.

The persisted ledger is still post-only. The projection does not claim independent topic provenance; the closed root admission and current compound scope supply that boundary. Its wrappers preserve topic metadata, neighboring posts, filtered reads, paging, and paginated search. Ordinary launches receive nil admission and no readback wrapper.

## Executed evidence

Read the complete `docs/acceptance/community-edit-readback-2026-10-11/after-preview-native01-complete.log`, summary, full test tree, and result note through EOF. The retained native run reports six actual methods and six passed executions, zero failures/skips/expected failures. Prior18 is separate historical evidence and is not added to this total.

The tests exercise behavior, not static labels. `CommunityEditingReadbackRefreshTests.swift:8` holds a real pre-acceptance snapshot until after accepted readback; line41 changes the navigation leaf during a held refresh; line69 injects a read transport failure and checks the accepted receipt/ledger plus exactly one write. `RootFactoryScenarioIsolationTests.swift:3586` exercises the actual factory, denial, current reader, new Original, same-storage reconstruction, and zero writes after reconstruction. Line3663 exercises every strict root factory and checks no real credentials, production dependencies, or unexpected external requests. The sixth method covers the adjacent mixed Reviews account admission. The authored seven projection tests and six admission tests remain meaningful source coverage, but native01 did not execute them and this review grants no additional execution credit.

Read the complete manual packet at `docs/acceptance/community-readback-manual-after-preview-2026-10-12/{README.md,manual-log.md,website-comparison.md,manifest.json}`. Independently checked all26 PNG hashes, byte sizes, PNG dimensions, and exact inventory against the manifest. Inspected original PNG files04,05,07,08,13,15,16,17,20,22,23. Tool display resizing is not an image edit; no replacement artifacts were created.

The log and inspected pixels agree on actual local Save→Done delivery, updated reader body and immediate receipt04, new Original/Draft05, persistent body after re-edit Cancel07, same-namespace cold-restored body13, foreign-topic denial15, and response-lost→reconcile-not-accepted→retry success16/17/20 followed by reader body+receipt22/23. Source `CommunityEditingViewModel.swift:218` and line221 explain why reopening clears the succeeded receipt state. The body persists through Cancel and cold restoration; the receipt is not claimed to persist through those transitions.

README lines24–34 correctly separate the primary new-Original family from the recovery success/receipt families. Each family has Light/Dark at default `large` and Accessibility Medium. These are26 captures, not26 tests or one stitched run. The inspected large-text originals retain the exact body, readable acceptance text, top actions, and body plus receipt in the shown viewport. The lower validation footer is outside the first viewport in08, not proof of permanent clipping.

The signed-out Helium comparison supports reader hierarchy and action context only. Its public topic differs from the synthetic fixture, and no live editor or mutation occurred. It supplies no authenticated permission, accepted live edit, or server-cooking proof.

## Limits that stay open

Ordinary touch/wheel scrolling, software-keyboard layout, spoken VoiceOver, landscape, measured hit targets, manual accepted-refresh read-failure UI, and held-request cold recovery remain unverified. The one wheel input with no visible movement does not establish a product scroll defect. Accessibility-target activation and keyboard-accessory Done are bounded interaction evidence, not substitutes for those passes. The native read-failure contract passed, but no manual read-failure UI claim follows.

Keep COMMUNITY-017 and COMMUNITY-041 partial. Do not certify topic metadata editing, production writes, formatted server readback, whole-ID mode coverage, or broader route parity. Reused the retained root-integration review and prior insertion, discard-action-layout, and category-restoration reviews for unchanged code; no new speculative regression campaign or duplicate acceptance credit.

## Technical Analysis

- **Problem**: Accepted fixture edit receipts did not update reader content or the next editor Original, and post-only ledger identity could misattribute acceptance across topics without root scope.
- **Solution**: The reviewed implementation adds closed fixture admission, current topic/post editor and receipt guards, accepted-only escaped plain-body read projection, and same-path dismissal refresh with existing generation/error boundaries. Native contracts and the new manual packet now support that bounded behavior. No product fix was needed in this review.

Only this ignored report was authored. No tracked source, project, evidence, registry, or index changes; no builds/tests, UI, Simulator, Helium, network, credentials, store access, PR operation, commit, or push. The isolated review worktree remains available so root can read the report. I release review ownership. Root retains publication/registry ownership and all UI/build/test lanes.
