# Native root integration — September 14, 2026

This is scoped integration evidence, not full authentication or website parity. The published main could not build the assembled native root. This change reconciles its declarations and account contracts, activates the retained native routes through the accepted account owner, and fixes an Account appearance defect found during manual acceptance.

Base: `dab94d3c802f94eb5b840e76bdf9b9c6845d5856`. Implementation branch: `fix/ios-integrate-published-runtime`. Lifecycle source: `d5761997a028168ea5cf287a713839c16f020033`. Final UI source: `79b794c2` (only Account styling and explanatory text differ). No earlier requirement is promoted to fully verified by this report.

## Technical Analysis

The active app now selects its fixture or production graph before constructing authentication, then uses one retained account owner. Root admission is stamped with the verified account revision. Late bootstrap results cannot admit an old account; subject navigation suspends without modifying unverified account bytes. Authentication changes drain admitted Review effects before local credential transactions. Failed cleanup preserves credentials while latching incomplete cleanup; a revision-changing failure revokes the old Review scope until readmission.

Strict fixture builds require explicit fixture selection. Positive isolation checks construct and exercise all 31 typed root factories with no production dependencies, real credential reads, or unexpected outbound requests. A separate negative test verifies deny-all transport records and rejects an attempted request. Positive and deliberate-negative evidence are not combined into a false clean-admission result.

Manual Dark switching exposed a separate presentation defect: `AppScreen` painted the dark background while Account left its navigation chrome automatic. The repair binds the navigation background and color scheme explicitly, using the existing Subject/Progress pattern. It does not alter authentication, persistence, transport, or external-navigation behavior.

## Automated checks

These are focused incremental checks, not a full clean build or full-suite claim. Complete local command logs and result bundles were read and retained outside publication; machine-specific paths are omitted here.

| Check | Source | Actual result |
| --- | --- | --- |
| Strict app/integration build-for-testing | `d5761997` | Passed |
| Positive strict root admission | `d5761997` | 2 passed, 0 failed/skipped; all 31 root factories exercised |
| Separate deny-all negative contract | `d5761997` | 1 passed, 0 failed/skipped; attempted request rejected locally |
| Focused account lifecycle | `d5761997` | 59 unique tests, 115 executions, 0 failed/skipped |
| Strict build-for-testing after appearance repair | `79b794c2` | Passed |

The lifecycle selection covers AccountLessonBootstrapTests, AccountSessionCleanupTests, NativeAccountTransitionBoundaryTests, SubjectNavigationSuspensionTests, RootReviewAccountEffectScopeTests, AuthenticationTransactionBoundaryTests and AuthenticationSignInCoordinatorTests. The final UI-only change reuses those unchanged lifecycle results; they were not rerun and are not described as a fresh run on `79b794c2`. Earlier failed compilation attempts remain failures, followed by the successful reconciled builds.

An independent hostless run also passed 47 authentication/recovery/coordinator tests under an OS network-denial policy. Those overlap the integration selection and are not added to its unique test count.

## Official website observation through Computer Use

Browser: Helium. Public [API Authentication reference](https://docs.api.wanikani.com/20170710/#authentication), observed September 14 at approximately 08:22, 08:40 and again after the fix at 08:48 UTC. No account or credential prerequisite. The rendered page has a left documentation navigator, a central Authentication heading and explanation, and a dark code-example column. It identifies the token as secret, links its source as Settings / API Tokens, and explains authenticated HTTPS requests. Its examples use neutral token placeholders.

Sequential comparison with the final native Account screen confirms source-location and secrecy guidance, a neutral placeholder, and a masked input. The native form adapts the documentation into a touch interface; API header/code examples are not user input fields. Native labels retain “API token” and distinguish a current session from replacing its token. The official token-management link was not opened. This is an official-documentation comparison, not observation of the owner's token page or live invalid-token behavior.

The public [First Lessons guide](https://knowledge.wanikani.com/getting-started/first-lessons/) was also inspected in rendered Helium at approximately 07:34–07:55 UTC. It shows lesson/review entry cards, Advanced selection, subject study and quiz progression. That discovery is retained but does not certify a final Lesson comparison in this integration.

Website screenshots were displayed inline by native Computer Use. Its documented screenshot interface did not provide a file-save operation in this session; these timestamped structure/URL observations are the durable reference. No private account screenshots, tokens, cookies, email addresses or subscription data are published.

## Manual Simulator log

All entries use an isolated iPhone 17 Simulator, iOS 26.0.1 (23A8464), portrait, deterministic `activeMidLevel` fixture. Default text means `large`; larger text means `accessibility-medium`. The actual running process was checked for explicit fixture arguments, a unique run namespace, UI-testing mode and deny-all networking before interaction. Final binary SHA-256: `c932ef75b08738a2ce5ba45bd087be02f8909e242ac9e5ad1e7531f7c557318a`. No production credential source was used. The final run's network-violation marker remained absent after the interactions.

These were manual taps, scrolls, text input and visible keyboard actions using Simulator/Computer Use, not XCUITest. A screenshot records the observed state; the steps below establish the interaction.

| Inventory IDs | Time UTC / source | Manual steps and observed result | Evidence / limits |
| --- | --- | --- | --- |
| AUTH-009, AUTH-013 | 08:34–08:35 / `d5761997` | Opened signed-in fixture app; Today showed 3 lessons/12 reviews. Tapped Settings, scrolled, opened Onboarding, tapped Back, then opened Authentication. Full native routes were reachable. | Route smoke only; startup loading and every card action not audited. |
| AUTH-016 | 08:36 / `d5761997` | On Account, tapped Continue with blank token. Inline prompt appeared; signed-in session remained. | Blank validation passed in Light/Default. |
| AUTH-005, AUTH-017 | 08:36–08:37 / `d5761997` | Entered synthetic invalid-token and tapped Continue. Rejection message appeared; current session remained. Tapped Cancel; error/draft cleared. | Fixture-only validation; no live token request. |
| AUTH-004, AUTH-006, AUTH-017 | 08:37–08:39 / `d5761997` | Focused masked field, showed software keyboard, entered synthetic text, manually tapped a visible letter key, then keyboard Go. Returned to Today; keyboard dismissed. | Verification progress too brief to inspect. Same persona data does not prove cross-account clearing. |
| AUTH-010 | 08:40–08:41 / `d5761997` | Opened Sign Out confirmation, tapped Cancel and remained signed in; repeated and confirmed. Signed-out form replaced tabs/current-session card. | Local fixture transaction only. |
| AUTH-003, AUTH-017 | 08:40–08:48 / before `d5761997`, after `79b794c2` | Reproduced Light→Dark failure in existing Account tab stack. After repair, repeated Light→Dark→Light→Dark in the same stack: title/status text followed appearance correctly. Read new token guidance in both modes. | [Before](AUTH-017-before-dark.png), [Light](AUTH-003-light-default.png), [Dark](AUTH-003-dark-default.png). Scoped visual pass. |
| AUTH-003, AUTH-004, AUTH-016 | 08:46–08:47 / `79b794c2` | Changed to Accessibility Medium in Dark, scrolled from session card to instructions/input, tapped blank Continue. Error, Cancel and Continue remained readable and reachable above tab bar. Tapped Back to Settings. | [Larger-text error state](AUTH-016-dark-accessibility-medium.png). Does not cover every keyboard/error combination. |
| AUTH-010 | 08:52–08:53 / `79b794c2` | Returned to Default text, opened Authentication again, tapped Sign Out and confirmed removal. Fresh signed-out Account screen displayed correctly in Dark with no tabs/current-session card. | [Final signed-out state](AUTH-010-signout-dark-default.png). |

Accessibility-tree inspection found a named secure token field, button roles, and Cancel's draft-clearing hint. This is not a VoiceOver result. At 08:49–08:50 UTC, manual inspection of Simulator Features and iOS Settings → Accessibility (Vision through the bottom sections) found no VoiceOver control. VoiceOver verification is blocked on this device/runtime pending an authorized VoiceOver-capable device or supported control path. No accessibility setting was changed during that inspection. Returning through the WaniKani breadcrumb resumed the existing Settings screen.

## Current requirement verdicts and remaining work

All scoped AUTH requirements remain **partial** at whole-requirement level. The observations above are direct substate evidence, not permission to mark an entire route complete.

- In-flight verification has no visible Cancel on the signed-out screen; the retained pre-integration screen has the same gap. Failed-verification Cancel was tested, not in-flight cancellation.
- Fixture authentication is in-memory and launch-state seeded. Relaunching with an authenticated flag does not prove saved-token persistence. Distinct-account manual clearing, persistence/relaunch and cleanup-failure UI remain open.
- Production cached startup is guarded by focused retained-owner contracts but was not exercised against real production dependencies or the owner's account.
- Loading, offline/server/rate-limit retry, orientation, all larger-text keyboard combinations and representative VoiceOver remain incomplete for this integrated authentication journey.
- Token-help destination behavior and protected website forms are not certified by the static instructions comparison.
- Today/Lessons/Reviews/Subjects/Progress/Settings/Extra Study/Community still require their own feature-level acceptance. Reaching a root route is not parity evidence for its children.

The historical inventory contains 357 requirements: 2 verified, 346 partial, 5 blocked-verification and 4 missing. Those are historical source verdicts, not 357 current integrated-app results. See the [preserved snapshot](../../provenance/requirements/current-2684c1ef.md). This integration promotes none, approves no exclusions and claims no full-parity completion.

Independent review covered account ownership/effect boundaries and the before/after final images. It found no blocker for this bounded integration; it is not a human GitHub approval. No live account mutation occurred. Publication must use the authorized private-repository PR workflow without changing protections, Actions, billing or visibility.
