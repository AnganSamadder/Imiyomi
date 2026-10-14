# Session boundary prerequisite extraction

Source extraction only, October 13, 2026. Publish branch
`publish/community-session-boundary-20261013` began clean at
f31eaf93a12acec2cf63979d59b76daf783613f0. The five requested files now match
0de96b9516dbe18296e713f461fdb3df41913b8b exactly. No new behavior or test coverage
was added. Prior Community worker drafts remain untouched;056/057/058 are parked.

The unchanged participant/ordinary-root assertions need boundaryAvailability,
fixtureReviewOnly and credentialStored. Their absence before this extraction is
a compilation/interface prerequisite, not a demonstrated behavioral RED in this
publish tree.

## Preserved behavior and root dependency

Nonblank stored credentials mean credentialStored, never verified authorization.
Default production boundaries remain unavailable and return no authorization/
revocation intent. Explicit fixtureReviewOnly permits local review intents only.
Cancel/dismiss restores the prior state; repeated review cannot replace it.
Load/invalidation/clear retires that snapshot, and active operations or failed
cleanup cannot be hidden by review preparation. Existing local clear/retry
ownership and all original assertions remain intact.

Only CommunitySessionViewModel.swift, CommunitySessionView.swift, the original
98-line CommunitySessionBoundaryAvailabilityTests.swift, the original changes to
CommunitySessionViewModelTests.swift, and AppContainerTests.swift's single
authorized-to-credentialStored expectation were transferred.

Root must separately apply the original AppContainer fixture factory hunk,
passing boundaryAvailability: .fixtureReviewOnly with the existing synthetic
recorder. The production factory must retain default .unavailable. Root owns
project registration/generation. No poll/vote runtime, view, test or Core source
is imported. The separate verified authorization coordinator's authorized state
is unchanged.

The VM depends on existing Combine/Foundation, CommunityAuthSessionStore and
persistence contracts. Focused tests inject only CommunityFixtureAuthSessionRecorder
or the existing held stores. The view keeps existing AppScreen/AppCard and
callbacks; no transport or Keychain initializer is added. Compiling generic
production store types in Core is not execution of those resources. Tests must
not construct default stores or read owner credentials.

## Original receipts, not current acceptance

At0de, `docs/acceptance/community-session-truthful-2026-10-12/` retains README,
red-test-source.swift.txt, red/green-tests.log, green-source-hashes.log and six
empty build logs. I read the complete test logs and hashes and confirmed every
build log has zero bytes. The original baseline-compatible33-line RED ran two
actual VM methods and failed five assertions under OS denial errno1. GREEN ran
the same two methods with retained/extended assertions, PASS in0.003s. VM/test
hashes match this extraction. No SwiftUI, AppContainer/native or manual pass
follows from those host receipts.

Do not execute the old script unchanged. Its ten-source closure references
CommunityPoll.swift and CommunityPollVoteWireContract.swift, absent from this
publish base. Its scratch/results are also historical, and its marker refusal
checks nonempty values rather than any presence. Root should use its admitted
current actual-source/native mechanism with unique outputs and fail-closed
environment handling, not import poll sources to satisfy the old recipe.

Smallest meaningful selection is the two unchanged boundary methods
`productionReviewCannotPromiseHandoff` and
`reviewCannotErasePresenceOrBypassCleanup`, then the existing stored-credential,
held-load and held-account-clear methods in CommunitySessionViewModelTests.
The one affected actual-root composition method is
`AppContainerTests.test_fixtureRuntime_whenEveryRootFactoryIsExercised_neverBuildsProductionDependenciesOrAllowsExternalTraffic`.
Root can pair that admission with its unchanged ordinary/participant-root
assertions after shared wiring. Do not run unrelated read-script tests merely
because they share the legacy session test file.

Current-tree native compilation, root checks and guarded synthetic UI inspection
remain root-owned and unexecuted here. Live authorization, server revocation,
voting, site callback/key-scope prerequisites and full Community parity remain
required and incomplete.

## Exact source fingerprints

SHA-256, with paths relative to apps/ios:

- WaniKani/FeaturesApp/Community/ViewModels/CommunitySessionViewModel.swift:
  `5873f9c3f08dfb4b43cde4767e1f755bb33e5a5c04a389167e28b4e387d3a702`
- WaniKani/FeaturesApp/Community/Views/CommunitySessionView.swift:
  `635f616fd49d9d2ca98e909ce2d240337f97547ee1619e78dd6fb69eae1df4f8`
- WaniKaniTests/ViewModelTests/CommunitySessionBoundaryAvailabilityTests.swift:
  `7e500ae1302b269d376acc70bf6278908b2f1fbcee35a31d5434c20f0ef4405b`
- WaniKaniTests/ViewModelTests/CommunitySessionViewModelTests.swift:
  `5c957c5ea7d9e5eeea2541bdecc84271c97172cb479e01a4c07308566a413b33`
- WaniKaniTests/ViewModelTests/AppContainerTests.swift:
  `910330c7fe954bb5cd4fa15f9659a53dd2d020f7b5aecb3dbf8ed30b60609f7d`

No build/test/parser job, GUI, network/store query, package install, commit/push,
owner phone or footage action occurred. Normal Mac sleep remains unchanged.

## Technical Analysis

- Problem: the clean publish base lacks the existing truthful session interface
  required by unchanged participant and ordinary-root assertions.
- Solution: extract the five original0de files/hunks without changing behavior
  or assertions, leaving shared factory injection and fresh verification to root.
