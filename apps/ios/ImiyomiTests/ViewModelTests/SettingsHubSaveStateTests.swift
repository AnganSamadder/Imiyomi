import Foundation
import Testing
import UIKit
import WaniKaniCore
@testable import WaniKani

@MainActor
@Suite("Settings persistence recovery")
struct SettingsHubSaveStateTests {
    @Test("Notification recovery models confirmation, exact destination, fixture isolation, and failure")
    func test_notificationSettingsRecovery_whenConfirmed_preservesSystemBoundary() {
        let recorder = InMemoryNotificationSettingsRecoveryRecorder()
        #expect(
            NotificationSettingsRecoveryFlow.destinationURL?.absoluteString
                == UIApplication.openNotificationSettingsURLString
        )
        #expect(NotificationSettingsRecoveryFlow.begin(from: .idle) == .confirming)
        #expect(
            NotificationSettingsRecoveryFlow.continueAfterConfirmation(
                isFixtureIsolated: true,
                recorder: recorder
            ) == .init(state: .recordedInFixture, urlToOpen: nil)
        )
        #expect(recorder.fixtureRecoveryCount == 1)
        #expect(
            NotificationSettingsRecoveryFlow.continueAfterConfirmation(
                isFixtureIsolated: false,
                recorder: recorder
            ) == .init(
                state: .opening,
                urlToOpen: NotificationSettingsRecoveryFlow.destinationURL
            )
        )
        #expect(recorder.fixtureRecoveryCount == 1)
        #expect(NotificationSettingsRecoveryFlow.completeOpen(accepted: false) == .failed)
        #expect(
            NotificationSettingsRecoveryFlow.completeOpen(accepted: true)
                == .awaitingForeground
        )
        #expect(
            NotificationSettingsRecoveryFlow.returnedToForeground(
                from: .awaitingForeground
            ) == .idle
        )
    }

    @Test("Dismissing a stale failure binding cannot overwrite a retry transition")
    func test_notificationSettingsRecovery_whenRetryStarts_staleDismissalPreservesOpeningState() {
        #expect(NotificationSettingsRecoveryFlow.dismissFailure(from: .failed) == .idle)
        #expect(NotificationSettingsRecoveryFlow.dismissFailure(from: .opening) == .opening)
        #expect(
            NotificationSettingsRecoveryFlow.dismissFailure(from: .awaitingForeground)
                == .awaitingForeground
        )
    }

    @Test("Website email explanation keeps website ownership and a credential-free handoff")
    func test_websiteEmailPreferences_whenPresented_mapsOfficialReadOnlyReference() {
        let presentation = WebsiteEmailPreferencesMapping.presentation
        #expect(presentation.access == .readOnlyReference)
        #expect(presentation.ownership == .officialWebsite)
        #expect(presentation.handoffDestination == .accountSettings)
        #expect(presentation.introduction.contains("cannot read or change your current website email choices"))
        #expect(presentation.introduction.contains("without sending your API token or app session"))
    }

    @Test("Website email preference handoff uses the credential-free account allowlist")
    func test_websiteEmailPreferences_whenHandoffContinues_enforcesSecureAccountBoundary() throws {
        let destination = WebsiteEmailPreferencesMapping.presentation.handoffDestination
        let approvedURL = try #require(SecureExternalHandoffPolicy.url(for: destination))

        #expect(approvedURL.absoluteString == "https://www.wanikani.com/settings/account")
        #expect(SecureExternalHandoffPolicy.isAllowed(approvedURL))
        #expect(approvedURL.user == nil)
        #expect(approvedURL.password == nil)
        #expect(approvedURL.query == nil)
        #expect(approvedURL.fragment == nil)

        let opening = SecureExternalHandoffFlow.begin(
            destination: destination,
            currentState: .idle,
            candidateURL: approvedURL
        )
        #expect(opening == .init(state: .opening(.accountSettings), urlToOpen: approvedURL))
        #expect(
            SecureExternalHandoffFlow.complete(
                destination: destination,
                accepted: true,
                currentState: opening.state
            ) == .idle
        )

        let unavailable = SecureExternalHandoffFlow.complete(
            destination: destination,
            accepted: false,
            currentState: opening.state
        )
        #expect(unavailable == .failed(.accountSettings, .unavailable))

        let rejectedURL = try #require(
            URL(string: "https://www.wanikani.com/settings/account?account=owner")
        )
        let rejected = SecureExternalHandoffFlow.begin(
            destination: destination,
            currentState: .idle,
            candidateURL: rejectedURL
        )
        #expect(
            rejected
                == .init(state: .failed(.accountSettings, .policyRejected), urlToOpen: nil)
        )
    }

    @Test("Sync freshness stays absent without an authoritative account source")
    func test_syncFreshness_whenSourceIsMissing_doesNotInferFromGlobalSettingsDate() async {
        let settings = makeSettings(lastSyncDate: Date(timeIntervalSince1970: 1_000))
        let persistence = RecordingSettingsPersistence(durableSettings: settings)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized),
            syncFreshnessClock: SettingsSyncTestClock(now: Date(timeIntervalSince1970: 2_000))
        )

        await sut.load()

        #expect(sut.lastSyncDate == settings.lastSyncDate)
        #expect(sut.syncFreshnessPresentation == nil)
    }

    @Test("Never-synced status names the exact data scope without exposing another account")
    func test_syncFreshness_whenAccountHasNeverSynced_presentsScopedEmptyState() {
        let now = Date(timeIntervalSince1970: 2_000)
        let context = SettingsSyncAccountContext(
            namespace: "fixture-account-a",
            dataScope: .coreAccountData
        )
        let sut = SettingsHubViewModel(
            persistence: RecordingSettingsPersistence(durableSettings: makeSettings()),
            notificationManager: SettingsSaveNotificationManager(state: .authorized),
            syncFreshnessSourceState: .neverSynced(context: context),
            syncFreshnessClock: SettingsSyncTestClock(now: now)
        )

        #expect(sut.syncFreshnessPresentation?.state == .neverSynced)
        #expect(sut.syncFreshnessPresentation?.accountNamespace == "fixture-account-a")
        #expect(sut.syncFreshnessPresentation?.lastSuccessfulSyncAt == nil)
        #expect(
            sut.syncFreshnessPresentation?.dataScopeDetail
                == "Covers the signed-in account, subjects, and assignments saved by the app."
        )
    }

    @Test("The exact 24-hour freshness boundary changes usable data from fresh to stale")
    func test_syncFreshness_whenClockReachesBoundary_transitionsToStaleButUsable() {
        let successfulSyncAt = Date(timeIntervalSince1970: 10_000)
        let clock = SettingsSyncTestClock(
            now: successfulSyncAt.addingTimeInterval(SettingsSyncFreshnessPolicy.freshnessInterval - 1)
        )
        let context = SettingsSyncAccountContext(
            namespace: "fixture-account-a",
            dataScope: .coreAccountData
        )
        let sut = SettingsHubViewModel(
            persistence: RecordingSettingsPersistence(durableSettings: makeSettings()),
            notificationManager: SettingsSaveNotificationManager(state: .authorized),
            syncFreshnessSourceState: .synchronized(
                context: context,
                successfulSyncAt: successfulSyncAt
            ),
            syncFreshnessClock: clock
        )

        #expect(sut.syncFreshnessPresentation?.state == .fresh)

        clock.now = successfulSyncAt.addingTimeInterval(SettingsSyncFreshnessPolicy.freshnessInterval)
        sut.refreshSyncFreshness()

        #expect(sut.syncFreshnessPresentation?.state == .staleButUsable)
        #expect(sut.syncFreshnessPresentation?.lastSuccessfulSyncAt == successfulSyncAt)
    }

    @Test("A failed attempt retains the exact successful timestamp only for verified usable data")
    func test_syncFreshness_whenLastAttemptFails_presentsRetainedDataAndRetryGuidance() {
        let successfulSyncAt = Date(timeIntervalSince1970: 10_000)
        let context = SettingsSyncAccountContext(
            namespace: "fixture-account-a",
            dataScope: .coreAccountData
        )
        let sut = SettingsHubViewModel(
            persistence: RecordingSettingsPersistence(durableSettings: makeSettings()),
            notificationManager: SettingsSaveNotificationManager(state: .authorized),
            syncFreshnessSourceState: .failedLastAttempt(
                context: context,
                failure: .offline,
                retainedData: .usable(lastSuccessfulSyncAt: successfulSyncAt)
            ),
            syncFreshnessClock: SettingsSyncTestClock(now: successfulSyncAt.addingTimeInterval(90_000))
        )

        #expect(sut.syncFreshnessPresentation?.state == .failedLastAttempt)
        #expect(sut.syncFreshnessPresentation?.lastSuccessfulSyncAt == successfulSyncAt)
        #expect(sut.syncFreshnessPresentation?.detail.contains("remains usable") == true)
        #expect(sut.syncFreshnessPresentation?.recoveryDetail.contains("Retry") == true)
        #expect(sut.syncFreshnessPresentation?.allowsSyncRetry == true)
    }

    @Test("Sync retry admits only one operation until the first finishes")
    func test_syncRetry_whenTappedTwice_runsSingleFlight() async {
        let coordinator = SettingsSyncRetryCoordinator()
        var attemptCount = 0
        let first = Task { @MainActor in
            await coordinator.retry {
                attemptCount += 1
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
        while !coordinator.isRetrying {
            await Task.yield()
        }

        await coordinator.retry {
            attemptCount += 1
        }
        await first.value

        #expect(attemptCount == 1)
        #expect(coordinator.isRetrying == false)
    }

    @Test("Replacing the account namespace clears the prior account timestamp")
    func test_syncFreshness_whenAccountNamespaceChanges_doesNotRetainPreviousAccountState() {
        let now = Date(timeIntervalSince1970: 100_000)
        let firstContext = SettingsSyncAccountContext(
            namespace: "fixture-account-a",
            dataScope: .coreAccountData
        )
        let replacementContext = SettingsSyncAccountContext(
            namespace: "fixture-account-b",
            dataScope: .coreAccountData
        )
        let sut = SettingsHubViewModel(
            persistence: RecordingSettingsPersistence(durableSettings: makeSettings()),
            notificationManager: SettingsSaveNotificationManager(state: .authorized),
            syncFreshnessSourceState: .synchronized(
                context: firstContext,
                successfulSyncAt: now.addingTimeInterval(-60)
            ),
            syncFreshnessClock: SettingsSyncTestClock(now: now)
        )

        sut.updateSyncFreshnessSourceState(.neverSynced(context: replacementContext))

        #expect(sut.syncFreshnessPresentation?.state == .neverSynced)
        #expect(sut.syncFreshnessPresentation?.accountNamespace == "fixture-account-b")
        #expect(sut.syncFreshnessPresentation?.lastSuccessfulSyncAt == nil)
    }

    @Test("Help search preserves observed result and empty states")
    func test_helpSearch_whenQueryChanges_distinguishesResultsFromEmptyState() {
        let sut = HelpKnowledgeViewModel()

        sut.query = "  NOTIFICATIONS  "

        #expect(sut.searchState == .results(query: "NOTIFICATIONS", count: 1))
        #expect(sut.searchResults.map(\.title) == ["Change My Email"])

        sut.query = "announcements"

        #expect(sut.searchState == .noResults(query: "announcements"))
        #expect(sut.searchResults.isEmpty)

        sut.clearSearch()

        #expect(sut.searchState == .browsing)
        #expect(sut.query.isEmpty)
    }

    @Test("Help search keeps raw whitespace input clearable")
    func test_helpSearch_whenQueryContainsOnlyWhitespace_keepsClearActionAvailable() {
        let sut = HelpKnowledgeViewModel()

        sut.query = "  \n  "

        #expect(sut.searchState == .browsing)
        #expect(sut.hasSearchInput)

        sut.clearSearch()

        #expect(sut.hasSearchInput == false)
    }

    @Test("Help catalog preserves the rendered category and method ordering")
    func test_helpCatalog_whenConstructed_preservesOfficialHierarchy() {
        #expect(
            HelpKnowledgeCategory.allCases.map(\.displayName) == [
                "Getting Started",
                "Account & Membership",
                "Payment & Billing",
                "WaniKani",
                "Japanese",
                "API & Third–Party Apps",
                "Widgets"
            ]
        )
        #expect(
            HelpMethodConcept.allCases.map(\.title) == [
                "Mnemonics",
                "Radicals",
                "Kanji",
                "Vocabulary",
                "Lessons & Reviews",
                "Spaced Repetition System"
            ]
        )
    }

    @Test("Third-party app support and the exact official guide route stay separate")
    func test_helpSupportResponsibility_whenScopeChanges_routesOnlyOfficialServiceIssues() {
        #expect(HelpSupportResponsibility.appClient.title == "Imiyomi")
        #expect(HelpSupportResponsibility.appClient.officialDestination == nil)
        #expect(HelpOfficialDestination.iosAppGuide.title == "Third-Party iOS Apps")
        let help = HelpKnowledgeViewModel()
        for query in ["  IMIYOMI  ", "The WaniKani iOS App"] {
            help.query = query
            #expect(help.searchResults.map(\.destination) == [.iosAppGuide])
        }
        #expect(
            HelpSupportResponsibility.wanikaniAccountOrService.officialDestination
                == .support
        )
        #expect(
            HelpOfficialLinkPolicy.url(for: .iosAppGuide)?.absoluteString
                == "https://knowledge.wanikani.com/api-and-third-party-apps/ios-app/"
        )
    }

    @Test("Help handoff allowlist accepts only exact fixed destinations")
    func test_helpOfficialLinkPolicy_whenURLVaries_rejectsLookalikesAndURLAdditions() throws {
        for destination in HelpOfficialDestination.allCases {
            let url = try #require(HelpOfficialLinkPolicy.url(for: destination))
            #expect(HelpOfficialLinkPolicy.isAllowed(url), "Expected \(destination.rawValue) to be allowed")
        }

        let rejected = [
            "http://knowledge.wanikani.com/",
            "https://knowledge.wanikani.com.evil.example/",
            "https://user@knowledge.wanikani.com/",
            "https://knowledge.wanikani.com:443/",
            "https://knowledge.wanikani.com/?token=secret",
            "https://knowledge.wanikani.com/#chat",
            "https://wanikani-status.com/unknown",
            "https://github.com/tofugu/another-project"
        ]

        for rawURL in rejected {
            #expect(HelpOfficialLinkPolicy.isAllowed(try #require(URL(string: rawURL))) == false)
        }
    }

    @Test("Help handoff flow rejects policy failures and recovers after an unavailable open")
    func test_helpOfficialHandoffFlow_whenOpenFails_supportsRetryWithoutDuplicateOpen() throws {
        let destination = HelpOfficialDestination.serviceStatus
        let allowedURL = try #require(HelpOfficialLinkPolicy.url(for: destination))

        let first = HelpOfficialHandoffFlow.begin(
            destination: destination,
            currentState: .idle,
            candidateURL: allowedURL
        )
        #expect(first.state == .opening(destination))
        #expect(first.urlToOpen == allowedURL)

        let duplicate = HelpOfficialHandoffFlow.begin(
            destination: destination,
            currentState: first.state,
            candidateURL: allowedURL
        )
        #expect(duplicate.state == first.state)
        #expect(duplicate.urlToOpen == nil)

        let failed = HelpOfficialHandoffFlow.complete(
            destination: destination,
            accepted: false,
            currentState: first.state
        )
        #expect(failed == .failed(destination, .unavailable))

        let retry = HelpOfficialHandoffFlow.begin(
            destination: destination,
            currentState: failed,
            candidateURL: allowedURL
        )
        #expect(retry.state == .opening(destination))
        #expect(retry.urlToOpen == allowedURL)

        let rejected = HelpOfficialHandoffFlow.begin(
            destination: .knowledgeGuide,
            currentState: .idle,
            candidateURL: URL(string: "https://knowledge.wanikani.com.evil.example/")
        )
        #expect(rejected.state == .failed(.knowledgeGuide, .policyRejected))
        #expect(rejected.urlToOpen == nil)
    }

    @Test("Help handoff flow rejects a different destination's approved URL")
    func test_helpOfficialHandoffFlow_whenApprovedURLDoesNotMatchDestination_rejectsOpen() throws {
        let requestedDestination = HelpOfficialDestination.support
        let differentApprovedURL = try #require(
            HelpOfficialLinkPolicy.url(for: .serviceStatus)
        )

        #expect(HelpOfficialLinkPolicy.isAllowed(differentApprovedURL))

        let transition = HelpOfficialHandoffFlow.begin(
            destination: requestedDestination,
            currentState: .idle,
            candidateURL: differentApprovedURL
        )

        #expect(transition.state == .failed(requestedDestination, .policyRejected))
        #expect(transition.urlToOpen == nil)
    }

    @Test("Public footer destinations preserve exact signup, Tofugu, support, and status boundaries")
    func test_publicFooterDestinations_whenResolved_keepExactRoutesDistinct() throws {
        #expect(
            HelpOfficialLinkPolicy.url(for: .publicSignup)?.absoluteString
                == "https://www.wanikani.com/signup"
        )
        #expect(
            HelpOfficialLinkPolicy.url(for: .publicTofugu)?.absoluteString
                == "https://www.tofugu.com/"
        )
        #expect(
            HelpOfficialLinkPolicy.url(for: .support)?.absoluteString
                == "https://knowledge.wanikani.com/"
        )
        #expect(
            HelpOfficialLinkPolicy.url(for: .serviceStatus)?.absoluteString
                == "https://wanikani-status.com/"
        )

        let signupURL = try #require(HelpOfficialLinkPolicy.url(for: .publicSignup))
        let tofuguURL = try #require(HelpOfficialLinkPolicy.url(for: .publicTofugu))
        let crossDestination = HelpOfficialHandoffFlow.begin(
            destination: .publicSignup,
            currentState: .idle,
            candidateURL: tofuguURL
        )

        #expect(HelpOfficialLinkPolicy.isAllowed(signupURL))
        #expect(HelpOfficialLinkPolicy.isAllowed(tofuguURL))
        #expect(crossDestination.state == .failed(.publicSignup, .policyRejected))
        #expect(crossDestination.urlToOpen == nil)
    }

    @Test("Public footer actions keep website signup separate from native token authentication")
    func test_publicFooterActions_whenMapped_doNotConflateSignupAndExistingUserSignIn() throws {
        #expect(
            HelpPublicFooterAction.allCases == [
                .joinUs,
                .existingUserSignIn,
                .tofugu
            ]
        )
        #expect(HelpPublicFooterAction.joinUs.route == .official(.publicSignup))
        #expect(HelpPublicFooterAction.existingUserSignIn.route == .nativeAPITokenAuthentication)
        #expect(HelpPublicFooterAction.tofugu.route == .official(.publicTofugu))
        let websiteLoginURL = try #require(URL(string: "https://www.wanikani.com/login"))
        let officialURLs = HelpOfficialDestination.allCases.compactMap {
            HelpOfficialLinkPolicy.url(for: $0)
        }
        #expect(officialURLs.contains(websiteLoginURL) == false)
    }

    @Test("Public footer exact URLs reject mutations and deceptive alternatives")
    func test_publicFooterLinkPolicy_whenURLIsMutated_rejectsBeforeHandoff() throws {
        let rejected = [
            "http://www.wanikani.com/signup",
            "https://user@www.wanikani.com/signup",
            "https://www.wanikani.com:443/signup",
            "https://www.wanikani.com/signup?source=app",
            "https://www.wanikani.com/signup#join",
            "https://www.wanikani.com/signup/extra",
            "https://www.wanikani.com.evil.example/signup",
            "https://www.tofugu.com/about",
            "https://www.tofugu.com/?token=secret",
            "https://xn--tofug-3ve.example/"
        ]

        for rawURL in rejected {
            let url = try #require(URL(string: rawURL))
            #expect(HelpOfficialLinkPolicy.isAllowed(url) == false, "Unexpected allow: \(rawURL)")
        }
    }

    @Test("Fixture footer handoff records one typed request and never requests a browser")
    func test_helpHandoffBoundary_inFixtureMode_recordsExactRequestWithoutSystemOpen() throws {
        let recorder = HelpInMemoryHandoffRecorder()
        let request = HelpOfficialHandoffRequest(
            destination: .publicSignup,
            url: try #require(HelpOfficialLinkPolicy.url(for: .publicSignup))
        )

        let preparation = HelpOfficialHandoffBoundary.prepare(
            request: request,
            systemActionPolicy: .fixtureBlocked,
            fixtureDisposition: .handled,
            recorder: recorder
        )

        #expect(preparation == .recordedInFixture(request))
        #expect(recorder.requests == [request])
    }

    @Test("Fixture Help handoff modes keep unavailable and policy rejection reachable without transport")
    func test_helpHandoffBoundary_whenFixtureModeVaries_preservesFailureSeams() throws {
        let recorder = HelpInMemoryHandoffRecorder()
        let request = HelpOfficialHandoffRequest(
            destination: .publicTofugu,
            url: try #require(HelpOfficialLinkPolicy.url(for: .publicTofugu))
        )

        #expect(
            HelpOfficialHandoffBoundary.prepare(
                request: request,
                systemActionPolicy: .fixtureBlocked,
                fixtureDisposition: .discarded,
                recorder: recorder
            ) == .unavailableInFixture(request)
        )
        #expect(
            HelpOfficialHandoffBoundary.prepare(
                request: request,
                systemActionPolicy: .fixtureBlocked,
                fixtureDisposition: .rejected,
                recorder: recorder
            ) == .rejected
        )
        #expect(recorder.requests == [request])
        #expect(
            HelpFixtureHandoffDisposition.resolved(
                arguments: ["WaniKani", "-FixtureExternalHandoffDiscarded"]
            ) == .discarded
        )
        #expect(
            HelpFixtureHandoffDisposition.resolved(
                arguments: ["WaniKani", "-FixtureExternalHandoffRejected"]
            ) == .rejected
        )
    }

    @Test("Footer handoff cancellation and accepted return restore idle for the next destination")
    func test_helpOfficialHandoffFlow_afterCancelOrReturn_restoresDestinationSafeState() throws {
        let signupURL = try #require(HelpOfficialLinkPolicy.url(for: .publicSignup))
        let signup = HelpOfficialHandoffFlow.begin(
            destination: .publicSignup,
            currentState: .idle,
            candidateURL: signupURL
        )
        #expect(signup.state == .opening(.publicSignup))

        let acceptedReturn = HelpOfficialHandoffFlow.complete(
            destination: .publicSignup,
            accepted: true,
            currentState: signup.state
        )
        #expect(acceptedReturn == .idle)

        let tofuguURL = try #require(HelpOfficialLinkPolicy.url(for: .publicTofugu))
        let tofugu = HelpOfficialHandoffFlow.begin(
            destination: .publicTofugu,
            currentState: acceptedReturn,
            candidateURL: tofuguURL
        )
        let unavailable = HelpOfficialHandoffFlow.complete(
            destination: .publicTofugu,
            accepted: false,
            currentState: tofugu.state
        )
        #expect(unavailable == .failed(.publicTofugu, .unavailable))
        #expect(
            HelpOfficialHandoffFlow.cancel(
                destination: .publicTofugu,
                currentState: unavailable
            ) == .idle
        )
    }

    @Test("Support adaptation returns to the public Knowledge entry instead of inventing a chat URL")
    func test_supportDestination_whenResolved_usesPublicKnowledgeEntry() throws {
        let url = try #require(HelpOfficialLinkPolicy.url(for: .support))

        #expect(url.absoluteString == "https://knowledge.wanikani.com/")
        #expect(url.host == "knowledge.wanikani.com")
        #expect(HelpOfficialDestination.support.detail.contains("Chat with Us"))
    }

    @Test("Fixture Help sharing records locally without requesting a system presentation")
    func test_helpShareBoundary_inFixtureMode_recordsExactRequestAndBlocksPresentation() throws {
        let recorder = HelpInMemoryShareRecorder()
        let request = try #require(HelpShareRequest.methodGuide())

        let preparation = HelpShareBoundary.prepare(
            request: request,
            systemActionPolicy: .fixtureBlocked,
            recorder: recorder
        )

        #expect(preparation == .recordedInFixture(request))
        #expect(recorder.requests == [request])
    }

    @Test("Production Help sharing presents only the exact allowlisted method guide")
    func test_helpShareBoundary_whenAllowed_rejectsStaleOrUnapprovedRequests() throws {
        let recorder = HelpInMemoryShareRecorder()
        let request = try #require(HelpShareRequest.methodGuide())

        #expect(
            HelpShareBoundary.prepare(
                request: request,
                systemActionPolicy: .allowed,
                recorder: recorder
            ) == .present(request)
        )
        #expect(recorder.requests.isEmpty)

        let unapproved = HelpShareRequest(
            title: request.title,
            message: request.message,
            url: try #require(URL(string: "https://example.invalid/share"))
        )
        #expect(
            HelpShareBoundary.prepare(
                request: unapproved,
                systemActionPolicy: .allowed,
                recorder: recorder
            ) == .rejected
        )
    }

    @Test("Help system actions inherit fixture isolation from process markers")
    func test_helpSystemActionPolicy_whenFixtureMarkerExists_blocksSystemUI() {
        #expect(
            HelpSystemActionPolicy.resolved(
                arguments: ["WaniKani", "-FixtureAccount"],
                environment: [:]
            ) == .fixtureBlocked
        )
        #expect(
            HelpSystemActionPolicy.resolved(
                arguments: ["WaniKani"],
                environment: ["WANIKANI_UI_TESTING": "1"]
            ) == .fixtureBlocked
        )
        #expect(
            HelpSystemActionPolicy.resolved(
                arguments: ["WaniKani"],
                environment: [:]
            ) == .allowed
        )
    }

    @Test("A current level-three grant reports free access without plan claims")
    func test_entitlementAccessPolicy_whenCurrentGrantStopsAtThree_reportsFreeAccess() {
        let information = WaniKaniEntitlementAccessPolicy.resolve(
            .current(
                WaniKaniEntitlementSnapshot(
                    isActive: true,
                    kind: .free,
                    maxLevelGranted: 3
                )
            )
        )

        #expect(information.state == .free)
        #expect(information.statusTitle == "Free access")
        #expect(information.statusDetail == "This account currently has access to levels 1–3.")
        #expect(information.freeRange == "Levels 1–3")
        #expect(information.premiumRange == "Levels 4–60")
    }

    @Test("Current recurring and lifetime grants report active premium access")
    func test_entitlementAccessPolicy_whenPremiumGrantIsCurrent_reportsActivePremium() {
        let recurringSnapshot = WaniKaniEntitlementSnapshot(
            subscription: Subscription(
                active: true,
                type: .recurring,
                maxLevelGranted: 60
            )
        )
        #expect(recurringSnapshot.kind == .recurring)

        for snapshot in [
            recurringSnapshot,
            WaniKaniEntitlementSnapshot(
                isActive: true,
                kind: .lifetime,
                maxLevelGranted: 60
            )
        ] {
            let information = WaniKaniEntitlementAccessPolicy.resolve(
                .current(snapshot)
            )

            #expect(information.state == .activePremium)
            #expect(information.statusTitle == "Premium active")
            #expect(
                information.statusDetail
                    == "This account currently has premium access to levels 4–60."
            )
        }
    }

    @Test("Unavailable and stale sources stay visibly distinct and fail closed")
    func test_entitlementAccessPolicy_whenSourceIsUnavailableOrStale_doesNotInferAccess() {
        let unavailable = WaniKaniEntitlementAccessPolicy.resolve(.unavailable)
        let stale = WaniKaniEntitlementAccessPolicy.resolve(.stale)

        #expect(unavailable.state == .unavailable)
        #expect(unavailable.statusTitle == "Access unavailable")
        #expect(unavailable.statusDetail.contains("No access level is being inferred"))
        #expect(stale.state == .stale)
        #expect(stale.statusTitle == "Access information may be stale")
        #expect(
            stale.statusDetail
                == "Saved access information may be out of date because a current account synchronization has not been confirmed."
        )
    }

    @Test("Contradictory or inactive premium grants do not manufacture entitlement")
    func test_entitlementAccessPolicy_whenGrantIsContradictoryOrInactive_failsClosed() {
        let contradictory = WaniKaniEntitlementAccessPolicy.resolve(
            .current(
                WaniKaniEntitlementSnapshot(
                    isActive: true,
                    kind: .free,
                    maxLevelGranted: 60
                )
            )
        )
        let inactivePremium = WaniKaniEntitlementAccessPolicy.resolve(
            .current(
                WaniKaniEntitlementSnapshot(
                    isActive: false,
                    kind: .recurring,
                    maxLevelGranted: 60
                )
            )
        )

        #expect(contradictory.state == .unavailable)
        #expect(inactivePremium.state == .unavailable)
    }

    @Test("Settings ViewModel hides absent access and resolves every injected source")
    func test_init_whenEntitlementSourceIsAbsentOrInjected_exposesOnlyAuthoritativeInformation() {
        let absentByDefault = SettingsHubViewModel(
            persistence: RecordingSettingsPersistence(durableSettings: makeSettings()),
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )
        let injectedSources: [(WaniKaniEntitlementSourceState, WaniKaniAccountAccessState)] = [
            (.unavailable, .unavailable),
            (
                .current(
                    WaniKaniEntitlementSnapshot(
                        isActive: true,
                        kind: .free,
                        maxLevelGranted: 3
                    )
                ),
                .free
            ),
            (
                .current(
                    WaniKaniEntitlementSnapshot(
                        isActive: true,
                        kind: .recurring,
                        maxLevelGranted: 60
                    )
                ),
                .activePremium
            ),
            (.stale, .stale),
        ]

        #expect(absentByDefault.accessInformation == nil)

        for (source, expectedState) in injectedSources {
            let sut = SettingsHubViewModel(
                persistence: RecordingSettingsPersistence(durableSettings: makeSettings()),
                notificationManager: SettingsSaveNotificationManager(state: .authorized),
                entitlementSourceState: source
            )

            #expect(sut.accessInformation?.state == expectedState)
        }

        absentByDefault.updateEntitlementSourceState(.unavailable)
        #expect(absentByDefault.accessInformation?.state == .unavailable)
        absentByDefault.updateEntitlementSourceState(nil)
        #expect(absentByDefault.accessInformation == nil)
    }

    @Test("Cancelling the first held load returns to a neutral retryable state")
    func test_load_whenHeldFirstLoadIsCancelled_restoresIdleWithoutFalseFailure() async {
        let persistence = CancellableSettingsLoadPersistence(
            settings: makeSettings(lessonBatchSize: 7),
            heldAttempts: [1]
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )

        let loadTask = Task { @MainActor in
            await sut.load()
        }
        await persistence.waitUntilAttemptIsHeld(1)

        #expect(sut.loadState == .loading)
        #expect(sut.isLoaded == false)
        #expect(sut.preferenceControlsDisabled == true)

        loadTask.cancel()
        await loadTask.value

        #expect(sut.loadState == .idle)
        #expect(sut.isLoaded == false)
        #expect(sut.preferenceControlsDisabled == true)

        await sut.load()

        #expect(sut.loadState == .loaded)
        #expect(sut.isLoaded == true)
        #expect(sut.lessonBatchSize == 7)
    }

    @Test("Cancelling a held refresh restores the last truthful loaded values")
    func test_load_whenHeldRefreshIsCancelled_preservesPriorLoadedState() async {
        let persistence = CancellableSettingsLoadPersistence(
            settings: makeSettings(lessonBatchSize: 8),
            heldAttempts: [2]
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )

        await sut.load()
        #expect(sut.loadState == .loaded)
        #expect(sut.lessonBatchSize == 8)

        let refreshTask = Task { @MainActor in
            await sut.load()
        }
        await persistence.waitUntilAttemptIsHeld(2)

        #expect(sut.loadState == .loading)
        #expect(sut.isLoaded == true)

        refreshTask.cancel()
        await refreshTask.value

        #expect(sut.loadState == .loaded)
        #expect(sut.isLoaded == true)
        #expect(sut.lessonBatchSize == 8)
        #expect(sut.preferenceControlsDisabled == false)
    }

    @Test("Cancelling Retry after a failed refresh preserves the retained failure state")
    func test_retryLoad_whenRetainedRefreshIsCancelled_preservesFailureDisclosure() async {
        let persistence = RecordingSettingsPersistence(
            durableSettings: makeSettings(lessonBatchSize: 8),
            loadFailureByAttempt: [2: .offline],
            holdLoadAttempts: [3]
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )

        await sut.load()
        await sut.load()

        #expect(sut.loadState == .failed(.offline))
        #expect(sut.isLoaded == true)
        #expect(sut.showsRetainedLoadStatus == true)

        let retryTask = Task { @MainActor in
            await sut.retryLoad()
        }
        await persistence.waitUntilFirstLoadIsHeld()

        #expect(sut.loadState == .loading)
        #expect(sut.preferenceControlsDisabled == true)

        retryTask.cancel()
        await persistence.releaseFirstLoad()
        await retryTask.value

        #expect(sut.loadState == .failed(.offline))
        #expect(sut.isLoaded == true)
        #expect(sut.showsRetainedLoadStatus == true)
        #expect(sut.preferenceControlsDisabled == true)
    }

    @Test("Disposing the Settings root cancels its owned load before late publication")
    func test_loadTaskOwner_whenRootIsDisposed_cancelsHeldLoad() async {
        let persistence = RecordingSettingsPersistence(
            durableSettings: makeSettings(lessonBatchSize: 8), holdFirstLoad: true
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )
        var owner: SettingsLoadTaskOwner? = SettingsLoadTaskOwner()
        weak var releasedOwner = owner
        var operationFinished = false
        var operationWasCancelled = false
        owner?.start {
            await sut.load()
            operationWasCancelled = Task.isCancelled
            operationFinished = true
        }
        await persistence.waitUntilFirstLoadIsHeld()
        owner = nil
        #expect(releasedOwner == nil)
        await persistence.releaseFirstLoad()
        while !operationFinished { await Task.yield() }
        #expect(operationWasCancelled)
        #expect(sut.isLoaded == false)
        #expect(sut.loadState != .loaded)
    }

    @Test("Leaving Settings cancels a held Retry and preserves the retained failure state")
    func test_loadTaskOwner_whenRouteLeavesDuringHeldRetry_preservesFailureDisclosure() async {
        let persistence = RecordingSettingsPersistence(
            durableSettings: makeSettings(lessonBatchSize: 8),
            loadFailureByAttempt: [2: .offline],
            holdLoadAttempts: [3]
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )
        let loadTaskOwner = SettingsLoadTaskOwner()

        await sut.load()
        await sut.load()

        loadTaskOwner.start {
            await sut.retryLoad()
        }
        await persistence.waitUntilFirstLoadIsHeld()

        #expect(loadTaskOwner.hasActiveTask == true)
        #expect(sut.loadState == .loading)
        #expect(sut.lessonBatchSize == 8)
        #expect(sut.preferenceControlsDisabled == true)

        loadTaskOwner.cancel()
        await persistence.releaseFirstLoad()
        while loadTaskOwner.hasActiveTask {
            await Task.yield()
        }

        #expect(loadTaskOwner.hasActiveTask == false)
        #expect(sut.loadState == .failed(.offline))
        #expect(sut.isLoaded == true)
        #expect(sut.lessonBatchSize == 8)
        #expect(sut.showsRetainedLoadStatus == true)
        #expect(sut.preferenceControlsDisabled == true)
    }

    @Test(
        "A superseded Settings load cannot publish after the newer success",
        arguments: SupersededLoadOutcome.allCases
    )
    fileprivate func test_load_whenOlderRequestFinishesAfterNewSuccess_keepsNewSettings(
        olderOutcome: SupersededLoadOutcome
    ) async {
        let olderSettings = makeSettings(lessonBatchSize: 3)
        let newerSettings = makeSettings(lessonBatchSize: 9)
        let persistence = InterleavingSettingsLoadPersistence(
            olderSettings: olderSettings,
            newerSettings: newerSettings
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )

        let olderTask = Task { @MainActor in
            await sut.load()
        }
        await persistence.waitUntilOlderLoadIsHeld()

        await sut.load()

        #expect(sut.loadState == .loaded)
        #expect(sut.isLoaded == true)
        #expect(sut.lessonBatchSize == 9)

        persistence.resolveOlderLoad(olderOutcome)
        await olderTask.value

        #expect(sut.loadState == .loaded)
        #expect(sut.isLoaded == true)
        #expect(sut.lessonBatchSize == 9)
    }

    @Test("Cancellation while permission is held cannot publish loaded settings")
    func test_load_whenPermissionReadIgnoresCancellation_restoresNeutralState() async {
        let persistence = RecordingSettingsPersistence(
            durableSettings: makeSettings(lessonBatchSize: 9)
        )
        let permissions = HeldSettingsPermissionManager()
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: permissions
        )

        let loadTask = Task { @MainActor in
            await sut.load()
        }
        await permissions.waitUntilPermissionReadIsHeld()
        loadTask.cancel()
        permissions.releasePermission(.authorized)
        await loadTask.value

        #expect(sut.loadState == .idle)
        #expect(sut.isLoaded == false)
        #expect(sut.lessonBatchSize == 5)
        #expect(sut.notificationPermissionState == .notRequested)
    }

    @Test("Permission loss does not write or supersede saved reminder intent")
    func test_load_whenDeniedPermissionRetainsSavedIntent_withoutWriting() async {
        let initial = makeSettings(lessonBatchSize: 9, notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(durableSettings: initial)
        let sut = SettingsHubViewModel(persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .denied))
        await sut.load()
        await sut.load()
        #expect(sut.notificationsEnabled)
        #expect(sut.lessonBatchSize == 9)
        #expect(sut.saveState == .idle)
        #expect(await persistence.recordedAttempts().isEmpty)
        #expect(await persistence.durableSnapshot() == initial)
    }

    @Test("A held failing load exposes loading and retries without manufacturing defaults")
    func test_load_whenFirstAttemptIsHeldAndFails_exposesLoadingFailureAndRetry() async {
        let initial = makeSettings(lessonBatchSize: 7)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            loadFailures: [.offline],
            holdFirstLoad: true
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )

        let loadTask = Task { @MainActor in
            await sut.load()
        }
        await persistence.waitUntilFirstLoadIsHeld()

        #expect(sut.loadState == .loading)
        #expect(sut.isLoaded == false)

        await persistence.releaseFirstLoad()
        await loadTask.value

        #expect(sut.loadState == .failed(.offline))
        #expect(sut.isLoaded == false)
        #expect(sut.lessonBatchSize == 5)

        await sut.retryLoad()

        #expect(sut.loadState == .loaded)
        #expect(sut.isLoaded == true)
        #expect(sut.lessonBatchSize == 7)
        let loadAttempts = await persistence.loadAttemptCount()
        #expect(loadAttempts == 2)
    }

    @Test("A failed refresh retains truthful values disabled until Retry replaces them")
    func test_load_whenRefreshFails_retainsVisibleSnapshotUntilRetrySucceeds() async {
        let original = makeSettings(lessonBatchSize: 7)
        let refreshed = makeSettings(lessonBatchSize: 9)
        let persistence = RecordingSettingsPersistence(
            durableSettings: original,
            loadFailureByAttempt: [2: .offline],
            holdLoadAttempts: [3]
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )

        await sut.load()
        #expect(sut.lessonBatchSize == 7)
        await sut.load()

        #expect(sut.loadState == .failed(.offline))
        #expect(sut.isLoaded == true)
        #expect(sut.showsRetainedLoadStatus == true)
        #expect(sut.lessonBatchSize == 7)
        #expect(sut.preferenceControlsDisabled == true)
        #expect(sut.canRetryLoad == true)

        await persistence.replaceDurableSettings(refreshed)
        let retry = Task { @MainActor in
            await sut.retryLoad()
        }
        await persistence.waitUntilFirstLoadIsHeld()

        #expect(sut.loadState == .loading)
        #expect(sut.isLoaded == true)
        #expect(sut.showsRetainedLoadStatus == true)
        #expect(sut.lessonBatchSize == 7)
        #expect(sut.preferenceControlsDisabled == true)

        await persistence.releaseFirstLoad()
        await retry.value

        #expect(sut.loadState == .loaded)
        #expect(sut.isLoaded == true)
        #expect(sut.showsRetainedLoadStatus == false)
        #expect(sut.lessonBatchSize == 9)
        #expect(sut.preferenceControlsDisabled == false)
        let loadAttempts = await persistence.loadAttemptCount()
        #expect(loadAttempts == 3)
    }

    @Test("A failed toggle stays visibly unsaved, retries exactly, and is not restored on relaunch")
    func test_setLessonAudioAutoplay_whenSaveFails_retainsIntentAndRetriesExactSnapshot() async {
        let initial = makeSettings(lessonAudioAutoplay: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailures: [.offline]
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )

        await sut.load()
        await sut.setLessonAudioAutoplay(false)

        let attempted = makeSettings(lessonAudioAutoplay: false)
        #expect(sut.lessonAudioAutoplay == false)
        #expect(
            sut.saveState == .failed(
                anchorFamily: .lessonAudioAutoplay,
                unresolvedFamilies: [.lessonAudioAutoplay],
                attempted: attempted,
                lastSuccessful: initial,
                failure: .offline,
                recovery: .retryOrRevert
            )
        )
        let durableAfterFailure = await persistence.durableSnapshot()
        #expect(durableAfterFailure == initial)

        let relaunched = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await relaunched.load()
        #expect(relaunched.lessonAudioAutoplay == true)

        await sut.retryFailedSave()

        #expect(sut.saveState == .idle)
        let durableAfterRetry = await persistence.durableSnapshot()
        let retryAttempts = await persistence.recordedAttempts()
        #expect(durableAfterRetry == attempted)
        #expect(retryAttempts == [attempted, attempted])
    }

    @Test("A failed Undo preference remains unsaved until its exact snapshot is retried")
    func test_setUndoButtonEnabled_whenSaveFails_retainsDurableValueUntilExactRetry() async {
        let initial = makeSettings(undoButtonEnabled: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailures: [.server]
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )

        await sut.load()
        await sut.setUndoButtonEnabled(false)

        let attempted = makeSettings(undoButtonEnabled: false)
        #expect(sut.undoButtonEnabled == false)
        #expect(
            sut.saveState == .failed(
                anchorFamily: .undoButton,
                unresolvedFamilies: [.undoButton],
                attempted: attempted,
                lastSuccessful: initial,
                failure: .server,
                recovery: .retryOrRevert
            )
        )
        let durableAfterFailure = await persistence.durableSnapshot()
        #expect(durableAfterFailure == initial)

        let relaunched = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await relaunched.load()
        #expect(relaunched.undoButtonEnabled == true)

        await sut.retryFailedSave()

        #expect(sut.saveState == .idle)
        let durableAfterRetry = await persistence.durableSnapshot()
        let retryAttempts = await persistence.recordedAttempts()
        #expect(durableAfterRetry == attempted)
        #expect(retryAttempts == [attempted, attempted])
    }

    @Test("A failed scalar change can revert without writing a false success")
    func test_revertFailedSave_whenBatchSizeSaveFails_restoresLastSuccessfulValue() async {
        let initial = makeSettings(lessonBatchSize: 5)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailures: [.server]
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )

        await sut.load()
        await sut.setLessonBatchSize(8)

        #expect(sut.lessonBatchSize == 8)
        #expect(sut.failedPreferenceFamily == .lessonBatchSize)
        #expect(sut.hasUnsavedPreference == true)

        await sut.revertFailedSave()

        #expect(sut.lessonBatchSize == 5)
        #expect(sut.saveState == .idle)
        let durableAfterRevert = await persistence.durableSnapshot()
        let revertAttempts = await persistence.recordedAttempts()
        #expect(durableAfterRevert == initial)
        #expect(revertAttempts.count == 1)
    }

    @Test("An enum failure identifies its family and preserves a typed rate-limit reason")
    func test_setReviewPresentationOrder_whenRateLimited_exposesTypedFailure() async {
        let initial = makeSettings(reviewPresentationOrder: .shuffled)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailures: [.rateLimited]
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )

        await sut.load()
        await sut.setReviewPresentationOrder(.apprenticeFirst)

        #expect(sut.reviewPresentationOrder == .apprenticeFirst)
        #expect(sut.failedPreferenceFamily == .reviewPresentationOrder)
        #expect(sut.saveFailure == .rateLimited)
        #expect(sut.saveFailureMessage?.contains("Review ordering") == true)
    }

    @Test("Reverting one failed family keeps and persists an unrelated coalesced draft")
    func test_revertFailedSave_afterHeldMultiFamilyFailures_preservesUnrelatedDraft() async {
        let initial = makeSettings()
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailures: [.server, .server],
            holdFirstSave: true
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )
        await sut.load()

        let firstEdit = Task { @MainActor in
            await sut.setLessonBatchSize(8)
        }
        await persistence.waitUntilFirstSaveIsHeld()
        await sut.setReviewAudioAutoplay(true)

        await persistence.releaseFirstSave()
        await firstEdit.value

        #expect(sut.failedPreferenceFamily == .reviewAudioAutoplay)
        #expect(sut.unresolvedPreferenceFamilies == [.lessonBatchSize, .reviewAudioAutoplay])
        #expect(sut.saveStatusTitle == "2 preferences not saved")
        #expect(sut.saveStatusMessage?.contains("Lesson batch size") == true)
        #expect(sut.saveStatusMessage?.contains("Review audio autoplay") == true)
        #expect(sut.saveStatusMessage?.contains("Retry saves all listed preferences") == true)
        #expect(sut.saveStatusMessage?.contains("Revert restores only Review audio autoplay") == true)
        #expect(sut.lessonBatchSize == 8)
        #expect(sut.reviewAudioAutoplay == true)

        await sut.revertFailedSave()

        let firstAttempt = makeSettings(lessonBatchSize: 8)
        let coalescedAttempt = makeSettings(reviewAudioAutoplay: true, lessonBatchSize: 8)
        let preservedDraft = makeSettings(lessonBatchSize: 8)
        let attempts = await persistence.recordedAttempts()
        let durable = await persistence.durableSnapshot()

        #expect(attempts == [firstAttempt, coalescedAttempt, preservedDraft])
        #expect(durable == preservedDraft)
        #expect(sut.lessonBatchSize == 8)
        #expect(sut.reviewAudioAutoplay == false)
        #expect(sut.saveState == .idle)
    }

    @Test("Retrying a failed coalesced snapshot saves every named unresolved family")
    func test_retryFailedSave_afterHeldMultiFamilyFailures_retriesEveryUnresolvedFamily() async {
        let initial = makeSettings()
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailures: [.server, .server],
            holdFirstSave: true
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )
        await sut.load()

        let firstEdit = Task { @MainActor in
            await sut.setLessonBatchSize(8)
        }
        await persistence.waitUntilFirstSaveIsHeld()
        await sut.setReviewAudioAutoplay(true)

        await persistence.releaseFirstSave()
        await firstEdit.value

        let coalescedAttempt = makeSettings(reviewAudioAutoplay: true, lessonBatchSize: 8)
        #expect(sut.failedPreferenceFamily == .reviewAudioAutoplay)
        #expect(sut.unresolvedPreferenceFamilies == [.lessonBatchSize, .reviewAudioAutoplay])
        #expect(sut.saveStatusMessage?.contains("Retry saves all listed preferences") == true)

        await sut.retryFailedSave()

        let firstAttempt = makeSettings(lessonBatchSize: 8)
        let attempts = await persistence.recordedAttempts()
        let durable = await persistence.durableSnapshot()
        #expect(attempts == [firstAttempt, coalescedAttempt, coalescedAttempt])
        #expect(durable == coalescedAttempt)
        #expect(sut.lessonBatchSize == 8)
        #expect(sut.reviewAudioAutoplay == true)
        #expect(sut.saveState == .idle)
    }

    @Test("Serialized writes publish the newest user intent after a held earlier write")
    func test_overlappingEdits_whenFirstWriteIsHeld_serializeAndKeepNewestSnapshot() async {
        let initial = makeSettings()
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            holdFirstSave: true
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized)
        )
        await sut.load()

        let firstEdit = Task { @MainActor in
            await sut.setLessonBatchSize(8)
        }
        await persistence.waitUntilFirstSaveIsHeld()

        await sut.setReviewAudioAutoplay(true)
        let heldAttempts = await persistence.recordedAttempts()
        #expect(heldAttempts.count == 1)

        await persistence.releaseFirstSave()
        await firstEdit.value

        let expected = makeSettings(reviewAudioAutoplay: true, lessonBatchSize: 8)
        let serializedAttempts = await persistence.recordedAttempts()
        let durableAfterSerializedWrites = await persistence.durableSnapshot()
        #expect(serializedAttempts.count == 2)
        #expect(durableAfterSerializedWrites == expected)
        #expect(sut.lessonBatchSize == 8)
        #expect(sut.reviewAudioAutoplay == true)
        #expect(sut.saveState == .idle)
    }

    @Test("Permission loss preserves enabled intent even when storage would reject a write")
    func test_load_whenStoredNotificationPermissionIsDenied_preservesIntentWithoutSaving() async {
        let initial = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(durableSettings: initial,
            saveFailures: [.storageUnavailable])
        let notifications = SettingsSaveNotificationManager(state: .denied)
        let sut = SettingsHubViewModel(persistence: persistence, notificationManager: notifications)
        await sut.load()
        #expect(sut.notificationsEnabled)
        #expect(notifications.cancelAllCallCount == 1)
        #expect(sut.saveState == .idle)
        #expect(await persistence.durableSnapshot() == initial)
        #expect(await persistence.recordedAttempts().isEmpty)
        await sut.refreshNotificationPermission()
        #expect(sut.notificationsEnabled)
        #expect(await persistence.recordedAttempts().isEmpty)
    }

    @Test("A failed explicit disable suppresses reminders through foreground until its durable retry")
    func test_failedReminderDisable_withSharedRuntime_staysOffUntilCommittedEnable() async {
        let fixture = ReminderTestFixture()
        let initial = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(durableSettings: initial,
            saveFailures: [.storageUnavailable])
        let runtime = AppStudyReminders(center: fixture.center, account: { fixture.owner },
            preference: { await persistence.durableSnapshot().notificationsEnabled },
            verify: { _ in }, now: { fixture.date })
        let sut = SettingsHubViewModel(persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized))
        sut.connectStudyReminders(runtime)
        await runtime.bootstrapSucceeded()
        await runtime.update(fixture.input(), for: fixture.owner)
        await sut.load()
        #expect(fixture.center.pending.count == 2)
        await sut.setNotificationsEnabled(false)
        #expect(sut.failedPreferenceFamily == .notifications)
        #expect(await persistence.durableSnapshot().notificationsEnabled)
        #expect(fixture.center.pending.isEmpty)
        await runtime.foreground()
        #expect(runtime.coordinator.status.phase == .disabled)
        #expect(fixture.center.pending.isEmpty)
        await sut.retryFailedSave()
        #expect(!(await persistence.durableSnapshot().notificationsEnabled))
        #expect(runtime.coordinator.status.phase == .disabled)
        await sut.setNotificationsEnabled(true)
        #expect(sut.saveState == .idle)
        #expect(runtime.coordinator.status.phase == .scheduled)
        #expect(fixture.center.pending.count == 2)
    }

    @Test("Shared reminder permission recovery preserves durable intent and reads back replacement requests")
    func test_reminderPermissionLoss_withSharedRuntime_retainsIntentAndRecovers() async {
        let fixture = ReminderTestFixture()
        let initial = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(durableSettings: initial)
        let permission = SettingsSaveNotificationManager(state: .authorized)
        let runtime = AppStudyReminders(center: fixture.center, account: { fixture.owner },
            preference: { await persistence.durableSnapshot().notificationsEnabled },
            verify: { _ in }, now: { fixture.date })
        let sut = SettingsHubViewModel(persistence: persistence, notificationManager: permission)
        sut.connectStudyReminders(runtime)
        await runtime.bootstrapSucceeded()
        await runtime.update(fixture.input(), for: fixture.owner)
        await sut.load()
        permission.updateState(.denied)
        fixture.center.authorization = .denied
        await sut.refreshNotificationPermission()
        #expect(sut.notificationsEnabled)
        #expect(sut.studyReminderStatus?.phase == .permissionDenied)
        #expect(fixture.center.pending.isEmpty)
        #expect(await persistence.recordedAttempts().isEmpty)
        permission.updateState(.authorized)
        fixture.center.authorization = .allowed
        await sut.refreshNotificationPermission()
        #expect(sut.notificationsEnabled)
        #expect(sut.studyReminderStatus?.phase == .scheduled)
        #expect(fixture.center.pending.count == 2)
        #expect(await persistence.recordedAttempts().isEmpty)
    }

    @Test("OS permission recovery clears an obsolete request failure without enabling reminders")
    func test_refreshNotificationPermission_afterRequestFailure_recoversWithoutManufacturingConsent() async {
        let initial = makeSettings(notificationsEnabled: false)
        let persistence = RecordingSettingsPersistence(durableSettings: initial)
        let notifications = SettingsSaveNotificationManager(
            state: .notRequested,
            requestAuthorizationFails: true
        )
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        await sut.setNotificationsEnabled(true)

        #expect(sut.notificationPermissionState == .notRequested)
        #expect(sut.notificationsEnabled == false)
        #expect(sut.notificationErrorMessage != nil)
        #expect(notifications.requestAuthorizationCallCount == 1)
        #expect(notifications.cancelAllCallCount == 1)
        let attemptsAfterRequestFailure = await persistence.recordedAttempts()
        #expect(attemptsAfterRequestFailure == [initial])

        notifications.updateState(.authorized)
        await sut.refreshNotificationPermission()

        #expect(sut.notificationPermissionState == .authorized)
        #expect(sut.notificationStatusText == "Allowed")
        #expect(sut.notificationErrorMessage == nil)
        #expect(sut.notificationsEnabled == false)
        #expect(notifications.requestAuthorizationCallCount == 1)
        #expect(notifications.cancelAllCallCount == 1)
        let attemptsAfterRecovery = await persistence.recordedAttempts()
        #expect(attemptsAfterRecovery == [initial])
    }

    @Test("An older permission refresh cannot clear a newer authorization failure")
    func test_refreshNotificationPermission_whenNewerRequestFails_discardsOlderRefresh() async {
        let initial = makeSettings(notificationsEnabled: false)
        let persistence = RecordingSettingsPersistence(durableSettings: initial)
        let notifications = HeldNotificationRefreshManager(initialState: .notRequested)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let olderRefresh = Task { @MainActor in
            await sut.refreshNotificationPermission()
        }
        await notifications.waitUntilRefreshIsHeld()

        await sut.setNotificationsEnabled(true)

        #expect(sut.notificationPermissionState == .notRequested)
        #expect(sut.notificationsEnabled == false)
        #expect(sut.notificationErrorMessage != nil)
        #expect(notifications.requestAuthorizationCallCount == 1)

        notifications.releaseHeldRefresh(with: .authorized)
        await olderRefresh.value

        #expect(sut.notificationPermissionState == .notRequested)
        #expect(sut.notificationStatusText == "Not requested")
        #expect(sut.notificationsEnabled == false)
        #expect(sut.notificationErrorMessage != nil)
        #expect(notifications.requestAuthorizationCallCount == 1)
        #expect(notifications.cancelAllCallCount == 1)
        let attempts = await persistence.recordedAttempts()
        #expect(attempts == [initial])
    }

    @Test("A newer disable supersedes an enable held in the authorization request")
    func test_setNotificationsEnabled_whenOlderEnableRequestIsHeld_newerDisableWins() async {
        let initial = makeSettings(notificationsEnabled: false)
        let persistence = RecordingSettingsPersistence(durableSettings: initial)
        let notifications = HeldNotificationAuthorizationRequestManager()
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let olderEnable = Task { @MainActor in
            await sut.setNotificationsEnabled(true)
        }
        await notifications.waitUntilRequestIsHeld()

        await sut.setNotificationsEnabled(false)
        notifications.releaseRequest(granted: true)
        await olderEnable.value

        #expect(sut.notificationPermissionState == .notRequested)
        #expect(sut.notificationsEnabled == false)
        #expect(sut.notificationErrorMessage == nil)
        #expect(notifications.requestAuthorizationCallCount == 1)
        #expect(notifications.currentStateCallCount == 1)
        #expect(notifications.cancelAllCallCount == 1)
        let attempts = await persistence.recordedAttempts()
        #expect(attempts == [initial])
    }

    @Test("A newer disable supersedes an enable held in its permission-state read")
    func test_setNotificationsEnabled_whenOlderEnableStateReadIsHeld_newerDisableWins() async {
        let initial = makeSettings(notificationsEnabled: false)
        let persistence = RecordingSettingsPersistence(durableSettings: initial)
        let notifications = HeldNotificationPostRequestStateManager()
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let olderEnable = Task { @MainActor in
            await sut.setNotificationsEnabled(true)
        }
        await notifications.waitUntilStateReadIsHeld()

        await sut.setNotificationsEnabled(false)
        notifications.releaseStateRead(with: .authorized)
        await olderEnable.value

        #expect(sut.notificationPermissionState == .notRequested)
        #expect(sut.notificationsEnabled == false)
        #expect(sut.notificationErrorMessage == nil)
        #expect(notifications.requestAuthorizationCallCount == 1)
        #expect(notifications.currentStateCallCount == 2)
        #expect(notifications.cancelAllCallCount == 1)
        let attempts = await persistence.recordedAttempts()
        #expect(attempts == [initial])
    }

    @Test("Cancelling a held enable cannot publish consent or persist a preference")
    func test_setNotificationsEnabled_whenEnableTaskIsCancelled_discardsHeldRequestResult() async {
        let initial = makeSettings(notificationsEnabled: false)
        let persistence = RecordingSettingsPersistence(durableSettings: initial)
        let notifications = HeldNotificationAuthorizationRequestManager()
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let enable = Task { @MainActor in
            await sut.setNotificationsEnabled(true)
        }
        await notifications.waitUntilRequestIsHeld()

        enable.cancel()
        notifications.releaseRequest(granted: true)
        await enable.value

        #expect(sut.notificationPermissionState == .notRequested)
        #expect(sut.notificationsEnabled == false)
        #expect(sut.notificationErrorMessage == nil)
        #expect(notifications.requestAuthorizationCallCount == 1)
        #expect(notifications.currentStateCallCount == 1)
        #expect(notifications.cancelAllCallCount == 0)
        let attempts = await persistence.recordedAttempts()
        #expect(attempts.isEmpty)
    }

    @Test("A cancelled enable held in persistence is compensated back to safe-off")
    func test_setNotificationsEnabled_whenHeldSaveIsCancelled_restoresDurableSafeOff() async {
        let initial = makeSettings(notificationsEnabled: false)
        let enabled = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            holdFirstSave: true
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let enable = Task { @MainActor in
            await sut.setNotificationsEnabled(true)
        }
        await persistence.waitUntilFirstSaveIsHeld()

        enable.cancel()
        await persistence.releaseFirstSave()
        await enable.value

        #expect(sut.notificationsEnabled == false)
        #expect(sut.saveState == .idle)
        #expect(notifications.cancelAllCallCount == 1)
        let durable = await persistence.durableSnapshot()
        let attempts = await persistence.recordedAttempts()
        #expect(durable == initial)
        #expect(attempts == [enabled, initial])
    }

    @Test("A newer disable remains durable when an older enable save resumes")
    func test_setNotificationsEnabled_whenEnableSaveIsHeld_newerDisableWinsDurably() async {
        let initial = makeSettings(notificationsEnabled: false)
        let enabled = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            holdFirstSave: true
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let olderEnable = Task { @MainActor in
            await sut.setNotificationsEnabled(true)
        }
        await persistence.waitUntilFirstSaveIsHeld()

        await sut.setNotificationsEnabled(false)
        await persistence.releaseFirstSave()
        await olderEnable.value

        #expect(sut.notificationsEnabled == false)
        #expect(sut.saveState == .idle)
        #expect(notifications.cancelAllCallCount == 1)
        let durable = await persistence.durableSnapshot()
        let attempts = await persistence.recordedAttempts()
        #expect(durable == initial)
        #expect(attempts == [enabled, initial])
    }

    @Test("A queued disable executes after the older save-loop owner is cancelled")
    func test_setNotificationsEnabled_whenDisableIsQueuedAndOlderEnableIsCancelled_safeOffStillExecutes() async {
        let initial = makeSettings(notificationsEnabled: false)
        let enabled = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            holdFirstSave: true
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let olderEnable = Task { @MainActor in
            await sut.setNotificationsEnabled(true)
        }
        await persistence.waitUntilFirstSaveIsHeld()

        await sut.setNotificationsEnabled(false)
        olderEnable.cancel()
        await persistence.releaseFirstSave()
        await olderEnable.value

        #expect(sut.notificationsEnabled == false)
        #expect(sut.saveState == .idle)
        #expect(notifications.cancelAllCallCount == 1)
        let durable = await persistence.durableSnapshot()
        let attempts = await persistence.recordedAttempts()
        #expect(durable == initial)
        #expect(attempts == [enabled, initial])
    }

    @Test("A queued disable retains Retry when the cancelled older loop sees safe-off fail")
    func test_setNotificationsEnabled_whenQueuedDisableFailsAfterOlderEnableCancellation_retryPersistsOff() async {
        let initial = makeSettings(notificationsEnabled: false)
        let enabled = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailureByAttempt: [2: .storageUnavailable],
            holdFirstSave: true
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let olderEnable = Task { @MainActor in
            await sut.setNotificationsEnabled(true)
        }
        await persistence.waitUntilFirstSaveIsHeld()

        await sut.setNotificationsEnabled(false)
        olderEnable.cancel()
        await persistence.releaseFirstSave()
        await olderEnable.value

        #expect(sut.notificationsEnabled == false)
        #expect(sut.failedPreferenceFamily == .notifications)
        #expect(sut.canRevertFailedSave == false)
        let durableBeforeRetry = await persistence.durableSnapshot()
        #expect(durableBeforeRetry == enabled)

        await sut.retryFailedSave()

        #expect(sut.notificationsEnabled == false)
        #expect(sut.saveState == .idle)
        let durableAfterRetry = await persistence.durableSnapshot()
        let attempts = await persistence.recordedAttempts()
        #expect(durableAfterRetry == initial)
        #expect(attempts == [enabled, initial, initial])
    }

    @Test("A cancelled directly owned disable retains Retry after its held save fails")
    func test_setNotificationsEnabled_whenDirectDisableIsCancelledAndFails_retryPersistsOff() async {
        let initial = makeSettings(notificationsEnabled: true)
        let safeOff = makeSettings(notificationsEnabled: false)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailureByAttempt: [1: .storageUnavailable],
            holdFirstSave: true
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let disable = Task { @MainActor in
            await sut.setNotificationsEnabled(false)
        }
        await persistence.waitUntilFirstSaveIsHeld()

        disable.cancel()
        await persistence.releaseFirstSave()
        await disable.value

        #expect(sut.notificationsEnabled == false)
        #expect(sut.failedPreferenceFamily == .notifications)
        #expect(sut.canRevertFailedSave == false)
        #expect(notifications.cancelAllCallCount == 1)
        let durableBeforeRetry = await persistence.durableSnapshot()
        #expect(durableBeforeRetry == initial)

        await sut.retryFailedSave()

        #expect(sut.notificationsEnabled == false)
        #expect(sut.saveState == .idle)
        let durableAfterRetry = await persistence.durableSnapshot()
        let attempts = await persistence.recordedAttempts()
        #expect(durableAfterRetry == safeOff)
        #expect(attempts == [safeOff, safeOff])
    }

    @Test("A failed safe-off compensation retains Retry until durable consent is off")
    func test_setNotificationsEnabled_whenStaleEnableSucceedsAndDisableFails_retryRecoversSafeOff() async {
        let initial = makeSettings(notificationsEnabled: false)
        let enabled = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailureByAttempt: [2: .storageUnavailable],
            holdFirstSave: true
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let olderEnable = Task { @MainActor in
            await sut.setNotificationsEnabled(true)
        }
        await persistence.waitUntilFirstSaveIsHeld()

        await sut.setNotificationsEnabled(false)
        await persistence.releaseFirstSave()
        await olderEnable.value

        #expect(sut.notificationsEnabled == false)
        #expect(sut.failedPreferenceFamily == .notifications)
        #expect(sut.canRevertFailedSave == false)
        let durableBeforeRetry = await persistence.durableSnapshot()
        #expect(durableBeforeRetry == enabled)

        await sut.retryFailedSave()

        #expect(sut.notificationsEnabled == false)
        #expect(sut.saveState == .idle)
        let durableAfterRetry = await persistence.durableSnapshot()
        let attempts = await persistence.recordedAttempts()
        #expect(durableAfterRetry == initial)
        #expect(attempts == [enabled, initial, initial])
    }

    @Test("A failed reminder disable stays off and offers Retry without a false Revert")
    func test_setNotificationsEnabled_whenDisableSaveFails_keepsOffAndOffersRetryOnly() async {
        let initial = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailures: [.storageUnavailable]
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )

        await sut.load()
        await sut.setNotificationsEnabled(false)

        let disabled = makeSettings(notificationsEnabled: false)
        #expect(sut.notificationsEnabled == false)
        #expect(notifications.cancelAllCallCount == 1)
        #expect(sut.failedPreferenceFamily == .notifications)
        #expect(sut.unresolvedPreferenceFamilies == [.notifications])
        #expect(sut.canRevertFailedSave == false)
        #expect(sut.saveStatusMessage?.contains("Retry saves all listed preferences") == true)
        let durableBeforeRetry = await persistence.durableSnapshot()
        #expect(durableBeforeRetry == initial)

        await sut.revertFailedSave()

        #expect(sut.notificationsEnabled == false)
        #expect(sut.saveState != .idle)
        #expect(notifications.cancelAllCallCount == 1)

        await sut.retryFailedSave()

        let attempts = await persistence.recordedAttempts()
        let durableAfterRetry = await persistence.durableSnapshot()
        #expect(attempts == [disabled, disabled])
        #expect(durableAfterRetry == disabled)
        #expect(sut.saveState == .idle)
        #expect(notifications.requestAuthorizationCallCount == 0)
    }

    @Test("A coalesced draft keeps a failed reminder cancellation Retry-only")
    func test_setNotificationsEnabled_whenDisableAndLaterDraftFail_keepsSafeFamilyRetryOnly() async {
        let initial = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailures: [.server, .server],
            holdFirstSave: true
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        let disableReminders = Task { @MainActor in
            await sut.setNotificationsEnabled(false)
        }
        await persistence.waitUntilFirstSaveIsHeld()
        await sut.setReviewAudioAutoplay(true)

        await persistence.releaseFirstSave()
        await disableReminders.value

        #expect(sut.failedPreferenceFamily == .reviewAudioAutoplay)
        #expect(sut.unresolvedPreferenceFamilies == [.reviewAudioAutoplay, .notifications])
        #expect(sut.canRevertFailedSave == false)
        #expect(sut.saveStatusMessage?.contains("Review audio autoplay") == true)
        #expect(sut.saveStatusMessage?.contains("Study reminders") == true)
        #expect(
            sut.saveStatusMessage?.contains(
                "The safe visible state for Study reminders cannot be reverted"
            ) == true
        )

        await sut.retryFailedSave()

        let firstAttempt = makeSettings(notificationsEnabled: false)
        let coalescedAttempt = makeSettings(
            reviewAudioAutoplay: true,
            notificationsEnabled: false
        )
        let attempts = await persistence.recordedAttempts()
        let durable = await persistence.durableSnapshot()
        #expect(attempts == [firstAttempt, coalescedAttempt, coalescedAttempt])
        #expect(durable == coalescedAttempt)
        #expect(sut.saveState == .idle)
        #expect(notifications.cancelAllCallCount == 1)
    }

    @Test("A separate edit after a failed reminder disable retains Retry-only until durable")
    func test_laterPreferenceEdit_afterReminderDisableAlreadyFailed_retainsThenNormalizesRecovery() async {
        let initial = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(
            durableSettings: initial,
            saveFailureByAttempt: [
                1: .storageUnavailable,
                2: .server,
                4: .rateLimited
            ]
        )
        let notifications = SettingsSaveNotificationManager(state: .authorized)
        let sut = SettingsHubViewModel(
            persistence: persistence,
            notificationManager: notifications
        )
        await sut.load()

        await sut.setNotificationsEnabled(false)

        #expect(sut.unresolvedPreferenceFamilies == [.notifications])
        #expect(sut.canRevertFailedSave == false)
        #expect(sut.notificationsEnabled == false)

        await sut.setReviewAudioAutoplay(true)

        let coalescedAttempt = makeSettings(
            reviewAudioAutoplay: true,
            notificationsEnabled: false
        )
        #expect(sut.failedPreferenceFamily == .reviewAudioAutoplay)
        #expect(sut.unresolvedPreferenceFamilies == [.reviewAudioAutoplay, .notifications])
        #expect(sut.canRevertFailedSave == false)
        #expect(sut.notificationsEnabled == false)
        #expect(
            sut.saveStatusMessage?.contains(
                "The safe visible state for Study reminders cannot be reverted"
            ) == true
        )

        await sut.retryFailedSave()

        #expect(sut.saveState == .idle)
        let durableAfterRetry = await persistence.durableSnapshot()
        #expect(durableAfterRetry == coalescedAttempt)

        await sut.setLessonBatchSize(8)

        #expect(sut.failedPreferenceFamily == .lessonBatchSize)
        #expect(sut.unresolvedPreferenceFamilies == [.lessonBatchSize])
        #expect(sut.canRevertFailedSave == true)
        #expect(sut.saveStatusMessage?.contains("Study reminders") == false)
        #expect(sut.notificationsEnabled == false)

        let firstAttempt = makeSettings(notificationsEnabled: false)
        let finalOrdinaryAttempt = makeSettings(
            reviewAudioAutoplay: true,
            lessonBatchSize: 8,
            notificationsEnabled: false
        )
        let attempts = await persistence.recordedAttempts()
        #expect(
            attempts == [
                firstAttempt,
                coalescedAttempt,
                coalescedAttempt,
                finalOrdinaryAttempt
            ]
        )
    }

    @Test("Failed reminder choices stay inactive until exact Retry commits them")
    func reminderChoicesOnlyBecomeActiveAfterVerifiedSave() async {
        let fixture = ReminderTestFixture()
        let initial = makeSettings(notificationsEnabled: true)
        let persistence = RecordingSettingsPersistence(durableSettings: initial,
            saveFailures: [.storageUnavailable])
        let runtime = AppStudyReminders(center: fixture.center, account: { fixture.owner }, preferences: {
            let saved = await persistence.durableSnapshot()
            return StudyReminderPreferences(enabled: saved.notificationsEnabled,
                configuration: saved.studyReminderConfiguration)
        }, verify: { _ in }, now: { fixture.date }, calendar: { fixture.calendar })
        let sut = SettingsHubViewModel(persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized))
        sut.connectStudyReminders(runtime)
        await runtime.bootstrapSucceeded()
        await runtime.update(fixture.input(), for: fixture.owner)
        await sut.load()
        let oldPlans = runtime.coordinator.status
        let selected = StudyReminderConfiguration(lessonMinuteOfDay: 480, minimumReviewCount: 6)
        await sut.setStudyReminderConfiguration(selected)
        #expect(sut.failedPreferenceFamily == .reminderConfiguration)
        #expect(sut.studyReminderConfiguration == selected)
        #expect(sut.savedStudyReminderConfiguration == .defaults)
        #expect(runtime.coordinator.status == oldPlans)
        await sut.retryFailedSave()
        #expect(sut.saveState == .idle)
        #expect(sut.savedStudyReminderConfiguration == selected)
        #expect(runtime.coordinator.status.requests.map(\.kind) == [.lesson])
        #expect(runtime.coordinator.status.requests.first.map { fixture.calendar.component(.hour, from: $0.date) } == 8)
        await sut.setReviewAudioAutoplay(true)
        #expect(await persistence.durableSnapshot().studyReminderConfiguration == selected)
        let reconstructed = SettingsHubViewModel(persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized))
        await reconstructed.load()
        #expect(reconstructed.studyReminderConfiguration == selected)
    }

    @Test("Reverting failed reminder choices keeps the last saved configuration")
    func revertingReminderChoicesDoesNotWriteDraftsAsActive() async {
        let initial = makeSettings()
        let persistence = RecordingSettingsPersistence(durableSettings: initial,
            saveFailures: [.storageUnavailable])
        let sut = SettingsHubViewModel(persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized))
        await sut.load()
        await sut.setStudyReminderConfiguration(StudyReminderConfiguration(reviewEnabled: false))
        #expect(sut.studyReminderConfiguration.reviewEnabled == false)
        #expect(sut.savedStudyReminderConfiguration.reviewEnabled)
        await sut.revertFailedSave()
        #expect(sut.studyReminderConfiguration == .defaults)
        #expect(sut.saveState == .idle)
        #expect(await persistence.recordedAttempts().count == 1)
    }

    @Test("Invalid reminder choices never enter persistence or change saved choices")
    func invalidReminderChoicesCannotActivateDefaultsOrWrite() async {
        let persistence = RecordingSettingsPersistence(durableSettings: makeSettings())
        let sut = SettingsHubViewModel(persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized))
        await sut.load()
        await sut.setStudyReminderConfiguration(StudyReminderConfiguration(lessonMinuteOfDay: 1_440))
        #expect(sut.reminderConfigurationErrorMessage != nil)
        #expect(sut.studyReminderConfiguration == .defaults)
        #expect(await persistence.recordedAttempts().isEmpty)
    }

    @Test("Unsupported settings format blocks controls with compatible-version recovery")
    func unsupportedFormatCannotManufactureLoadedChoices() async {
        let persistence = RecordingSettingsPersistence(durableSettings: makeSettings(),
            loadFailures: [.unsupportedFormat])
        let sut = SettingsHubViewModel(persistence: persistence,
            notificationManager: SettingsSaveNotificationManager(state: .authorized))
        await sut.load()
        #expect(!sut.isLoaded)
        #expect(sut.loadState == .failed(.unsupportedFormat))
        #expect(SettingsPersistenceFailure.unsupportedFormat.recoveryMessage.contains("compatible app version"))
        #expect(await persistence.recordedAttempts().isEmpty)
    }

    private func makeSettings(
        lessonAudioAutoplay: Bool = true,
        reviewAudioAutoplay: Bool = false,
        lessonBatchSize: Int = 5,
        reviewPresentationOrder: ReviewPresentationOrder = .shuffled,
        notificationsEnabled: Bool = false,
        undoButtonEnabled: Bool = true,
        lastSyncDate: Date? = nil
    ) -> StudySettingsSnapshot {
        StudySettingsSnapshot(
            pronunciationVoicePreference: .preferMasculine,
            lessonAudioAutoplay: lessonAudioAutoplay,
            reviewAudioAutoplay: reviewAudioAutoplay,
            extraStudyAudioAutoplay: false,
            lessonBatchSize: lessonBatchSize,
            maximumDailyLessons: 15,
            interleaveAdvancedLessons: true,
            reviewSRSUpdateIndicator: true,
            reviewPresentationOrder: reviewPresentationOrder,
            notificationsEnabled: notificationsEnabled,
            undoButtonEnabled: undoButtonEnabled,
            lastSyncDate: lastSyncDate
        )
    }
}

private final class SettingsSyncTestClock: SettingsSyncFreshnessClock, @unchecked Sendable {
    var now: Date

    init(now: Date) {
        self.now = now
    }

    func currentDate() -> Date {
        now
    }
}

@MainActor
@Suite("Extra Study read recovery")
private struct ExtraStudyLoadRecoveryTests {
    @Test("A saved session is restored before a held refresh and survives cancellation exactly")
    func test_load_whenSavedSessionRefreshIsHeldAndCancelled_preservesExactSession() async {
        let subject = makeExtraStudyRecoverySubject(id: 801)
        let savedSession = makeExtraStudyRecoverySession(subject: subject, answer: "dra")
        let store = ExtraStudyRecoverySessionStore(session: savedSession)
        let repository = ExtraStudyRecoveryRepository(
            outcomes: [.success(makeExtraStudyRecoverySnapshot(subject: subject))],
            heldAttempts: [1]
        )
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        let loadTask = Task { @MainActor in
            await sut.load()
        }
        await repository.waitUntilAttemptIsHeld(1)

        #expect(sut.state == .loading)
        #expect(sut.isShowingStaleSession == true)
        #expect(sut.staleSessionRecovery?.summaryText == "Recent Lessons: 1 of 1 items left")
        #expect(sut.loadStatusMessage.contains("Recent Lessons: 1 of 1 items left"))
        #expect(sut.currentSubject == subject)
        #expect(sut.userAnswer == "dra")
        #expect(store.session == savedSession)

        loadTask.cancel()
        await loadTask.value

        #expect(sut.state == .idle)
        #expect(sut.loadFailure == nil)
        #expect(sut.currentSubject == subject)
        #expect(sut.userAnswer == "dra")
        #expect(store.session == savedSession)
        #expect(store.saveCount == 0)
        #expect(store.clearCount == 0)
    }

    @Test("Cancellation after a nonthrowing held settings read restores audio preferences")
    func test_load_whenSettingsReadIgnoresCancellation_restoresAudioAndSkipsQueueRead() async {
        let settings = HeldExtraStudySettingsRepository(
            settings: makeExtraStudySettingsSnapshot(
                voice: .feminineOnly,
                autoplay: true
            )
        )
        let repository = ExtraStudyRecoveryRepository(outcomes: [.success(.empty)])
        let sut = ExtraStudyViewModel(
            repository: repository,
            settingsRepository: settings
        )

        let loadTask = Task { @MainActor in
            await sut.load()
        }
        await settings.waitUntilSettingsReadIsHeld()
        loadTask.cancel()
        settings.releaseSettingsRead()
        await loadTask.value

        #expect(sut.state == .idle)
        #expect(sut.pronunciationVoicePreference == .preferMasculine)
        #expect(sut.shouldAutoplayAudio == false)
        #expect(repository.fetchCount == 0)
    }

    @Test("Repeated offline retries keep the same session and reset after success")
    func test_load_whenOfflineRepeatedly_preservesSessionWithoutDuplicateWork() async {
        let subject = makeExtraStudyRecoverySubject(id: 802)
        let savedSession = makeExtraStudyRecoverySession(subject: subject, answer: "draft")
        let expectedSnapshot = makeExtraStudyRecoverySnapshot(subject: subject)
        let store = ExtraStudyRecoverySessionStore(session: savedSession)
        let repository = ExtraStudyRecoveryRepository(outcomes: [
            .failure(.noConnection),
            .failure(.noConnection),
            .success(expectedSnapshot)
        ])
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)

        await sut.load()

        #expect(sut.loadFailure == .offline)
        #expect(sut.consecutiveLoadFailureCount == 1)
        #expect(sut.isShowingStaleSession == true)
        #expect(sut.currentSubject == subject)
        #expect(sut.userAnswer == "draft")
        #expect(store.session == savedSession)

        await sut.load()

        #expect(sut.loadFailure == .offline)
        #expect(sut.consecutiveLoadFailureCount == 2)
        #expect(sut.loadStatusMessage.contains("2 attempts"))
        #expect(sut.currentSubject == subject)
        #expect(sut.userAnswer == "draft")
        #expect(store.session == savedSession)

        await sut.load()

        #expect(sut.state == .loaded)
        #expect(sut.loadFailure == nil)
        #expect(sut.consecutiveLoadFailureCount == 0)
        #expect(sut.currentSubject == subject)
        #expect(sut.userAnswer == "draft")
        #expect(store.session == savedSession)
        #expect(store.saveCount == 0)
        #expect(store.clearCount == 0)
        #expect(repository.fetchCount == 3)
    }

    @Test("Typed failures name the saved mode and progress until retry succeeds")
    func test_retryLoad_whenSavedModeRefreshFails_exposesExactRecoveryContextUntilSuccess() async {
        let scenarios: [(
            mode: ExtraStudyMode,
            failure: NetworkError,
            expectedLoadFailure: ExtraStudyViewModel.LoadFailure,
            expectedSummary: String
        )] = [
            (
                .recentLessons,
                .noConnection,
                .offline,
                "Recent Lessons: 1 of 1 items left"
            ),
            (
                .recentMistakes,
                .serverError(statusCode: 503),
                .server(statusCode: 503),
                "Recent Mistakes: 1 of 1 items left"
            ),
            (
                .burnedItems,
                .rateLimited(retryAfter: 3),
                .rateLimited(retryAfter: 3),
                "Burned Items: 1 of 1 items left"
            )
        ]

        for (offset, scenario) in scenarios.enumerated() {
            let subject = makeExtraStudyRecoverySubject(id: 820 + offset)
            let savedSession = makeExtraStudyRecoverySession(
                subject: subject,
                answer: "saved draft",
                mode: scenario.mode
            )
            let store = ExtraStudyRecoverySessionStore(session: savedSession)
            let clock = ExtraStudyTestClock(now: Date(timeIntervalSince1970: 300))
            let repository = ExtraStudyRecoveryRepository(outcomes: [
                .failure(scenario.failure),
                .success(makeExtraStudyRecoverySnapshot(subject: subject))
            ])
            let sut = ExtraStudyViewModel(
                repository: repository,
                sessionStore: store,
                clock: { clock.now }
            )

            await sut.load()

            #expect(sut.loadFailure == scenario.expectedLoadFailure)
            #expect(sut.staleSessionRecovery?.summaryText == scenario.expectedSummary)
            #expect(sut.loadStatusMessage.contains(scenario.expectedSummary))
            #expect(sut.currentSubject == subject)
            #expect(sut.userAnswer == "saved draft")
            #expect(store.session == savedSession)

            clock.now = Date(timeIntervalSince1970: 303)
            await sut.retryLoad()

            #expect(sut.state == .loaded)
            #expect(sut.loadFailure == nil)
            #expect(sut.staleSessionRecovery == nil)
            #expect(sut.currentSubject == subject)
            #expect(sut.userAnswer == "saved draft")
            #expect(store.session == savedSession)
            #expect(store.saveCount == 0)
            #expect(store.clearCount == 0)
            #expect(repository.fetchCount == 2)
        }
    }

    @Test("A 503 response remains distinct from an offline response")
    func test_load_whenServerReturns503_exposesServerRecovery() async {
        let repository = ExtraStudyRecoveryRepository(outcomes: [
            .failure(.serverError(statusCode: 503))
        ])
        let sut = ExtraStudyViewModel(repository: repository)

        await sut.load()

        #expect(sut.loadFailure == .server(statusCode: 503))
        #expect(sut.loadStatusMessage.contains("503"))
    }

    @Test("A 429 deadline blocks early retry and opens exactly at its boundary")
    func test_retryLoad_whenRateLimited_enforcesRetryDeadlineWithoutChangingSession() async {
        let subject = makeExtraStudyRecoverySubject(id: 803)
        let savedSession = makeExtraStudyRecoverySession(subject: subject, answer: "pres")
        let store = ExtraStudyRecoverySessionStore(session: savedSession)
        let clock = ExtraStudyTestClock(now: Date(timeIntervalSince1970: 100))
        let repository = ExtraStudyRecoveryRepository(outcomes: [
            .failure(.rateLimited(retryAfter: 3)),
            .success(makeExtraStudyRecoverySnapshot(subject: subject))
        ])
        let sut = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            clock: { clock.now }
        )

        await sut.load()

        #expect(sut.loadFailure == .rateLimited(retryAfter: 3))
        #expect(sut.retryNotBefore == Date(timeIntervalSince1970: 103))
        #expect(sut.loadStatusMessage.contains("3 seconds"))
        #expect(sut.canRetryLoad == false)

        await sut.load()
        await sut.retryLoad()

        #expect(repository.fetchCount == 1)
        #expect(store.session == savedSession)
        #expect(sut.currentSubject == subject)
        #expect(sut.userAnswer == "pres")

        clock.now = Date(timeIntervalSince1970: 103)
        #expect(sut.canRetryLoad == true)

        await sut.retryLoad()

        #expect(repository.fetchCount == 2)
        #expect(sut.state == .loaded)
        #expect(sut.retryNotBefore == nil)
        #expect(store.session == savedSession)
        #expect(store.saveCount == 0)
        #expect(store.clearCount == 0)
    }

    @Test("An oversized 429 wait is bounded before deadline arithmetic")
    func test_load_whenRateLimitedWaitIsOversized_boundsVisibleWaitAndDeadline() async {
        let clock = ExtraStudyTestClock(now: Date(timeIntervalSince1970: 100))
        let repository = ExtraStudyRecoveryRepository(outcomes: [
            .failure(.rateLimited(retryAfter: Int.max))
        ])
        let sut = ExtraStudyViewModel(
            repository: repository,
            clock: { clock.now }
        )

        await sut.load()

        #expect(
            sut.loadFailure == .rateLimited(
                retryAfter: ExtraStudyViewModel.maximumRetryAfterSeconds
            )
        )
        #expect(
            sut.retryNotBefore == Date(
                timeIntervalSince1970: 100
                    + TimeInterval(ExtraStudyViewModel.maximumRetryAfterSeconds)
            )
        )
        #expect(
            sut.loadStatusMessage
                == "Extra Study requests are temporarily limited. This app will allow another "
                + "attempt in \(ExtraStudyViewModel.maximumRetryAfterSeconds) seconds."
        )
        #expect(!sut.loadStatusMessage.contains("WaniKani asked"))
        #expect(sut.canRetryLoad == false)
    }

    @Test(
        "A non-positive 429 wait remains immediately retryable without numeric wait copy",
        arguments: [0, -3]
    )
    func test_load_whenRateLimitedWaitIsNonPositive_doesNotCreateRetryDeadline(
        retryAfter: Int
    ) async {
        let repository = ExtraStudyRecoveryRepository(outcomes: [
            .failure(.rateLimited(retryAfter: retryAfter))
        ])
        let sut = ExtraStudyViewModel(repository: repository)

        await sut.load()

        #expect(sut.loadFailure == .rateLimited(retryAfter: 0))
        #expect(sut.retryNotBefore == nil)
        #expect(sut.loadStatusMessage.contains("Try again shortly"))
        #expect(!sut.loadStatusMessage.contains("0 seconds"))
        #expect(sut.canRetryLoad == true)
    }

    @Test("A held read rejects concurrent Retry and raw load callers")
    func test_load_whenRetryIsHeld_isSingleFlightAtReadBoundary() async {
        let subject = makeExtraStudyRecoverySubject(id: 804)
        let savedSession = makeExtraStudyRecoverySession(subject: subject, answer: "one")
        let store = ExtraStudyRecoverySessionStore(session: savedSession)
        let repository = ExtraStudyRecoveryRepository(
            outcomes: [
                .failure(.noConnection),
                .success(makeExtraStudyRecoverySnapshot(subject: subject))
            ],
            heldAttempts: [2]
        )
        let sut = ExtraStudyViewModel(repository: repository, sessionStore: store)
        await sut.load()

        let firstRetry = Task { @MainActor in
            await sut.retryLoad()
        }
        await repository.waitUntilAttemptIsHeld(2)

        await sut.retryLoad()
        await sut.load()

        #expect(repository.fetchCount == 2)
        #expect(store.session == savedSession)

        firstRetry.cancel()
        await firstRetry.value

        #expect(repository.fetchCount == 2)
        #expect(store.session == savedSession)
    }

    @Test("Protected legacy retries cannot bypass a 429 deadline")
    func test_load_whenProtectedLegacySessionIsRateLimited_blocksRawRetryUntilBoundary() async {
        let subject = makeExtraStudyRecoverySubject(id: 805)
        let legacySession = ExtraStudySessionSnapshot(
            phase: .active,
            modeRawValue: ExtraStudyMode.recentLessons.rawValue,
            queueSubjectIDs: [subject.id],
            currentIndex: 0,
            questionType: .meaning,
            feedback: .none,
            userAnswer: "legacy",
            completedQuestionCount: 0,
            completedSubjectCount: 0
        )
        let store = ExtraStudyRecoverySessionStore(session: legacySession)
        let clock = ExtraStudyTestClock(now: Date(timeIntervalSince1970: 200))
        let repository = ExtraStudyRecoveryRepository(outcomes: [
            .failure(.rateLimited(retryAfter: 3)),
            .success(makeExtraStudyRecoverySnapshot(subject: subject))
        ])
        let sut = ExtraStudyViewModel(
            repository: repository,
            sessionStore: store,
            clock: { clock.now }
        )

        await sut.load()

        #expect(sut.hasProtectedLegacySession == true)
        #expect(sut.staleSessionRecovery?.summaryText == "Recent Lessons: 1 saved item")
        #expect(sut.loadStatusMessage.contains("Recent Lessons: 1 saved item"))
        #expect(sut.retryNotBefore == Date(timeIntervalSince1970: 203))
        await sut.load()

        #expect(repository.fetchCount == 1)
        #expect(store.session == legacySession)

        clock.now = Date(timeIntervalSince1970: 203)
        await sut.load()

        #expect(repository.fetchCount == 2)
        #expect(sut.state == .loaded)
        #expect(sut.hasProtectedLegacySession == false)
        #expect(sut.currentSubject == subject)
        #expect(sut.userAnswer == "legacy")
    }
}

private enum SupersededLoadOutcome: CaseIterable, Sendable {
    case success
    case failure
    case cancellation
}

@MainActor
private final class InterleavingSettingsLoadPersistence:
    SettingsPersistenceProtocol,
    @unchecked Sendable
{
    private let olderSettings: StudySettingsSnapshot
    private let newerSettings: StudySettingsSnapshot
    private var loadCount = 0
    private var olderContinuation: CheckedContinuation<StudySettingsSnapshot, any Error>?

    init(
        olderSettings: StudySettingsSnapshot,
        newerSettings: StudySettingsSnapshot
    ) {
        self.olderSettings = olderSettings
        self.newerSettings = newerSettings
    }

    func loadStudySettings() async throws -> StudySettingsSnapshot {
        loadCount += 1
        guard loadCount == 1 else { return newerSettings }
        return try await withCheckedThrowingContinuation { continuation in
            olderContinuation = continuation
        }
    }

    func saveStudySettings(_: StudySettingsSnapshot) async throws {}

    func waitUntilOlderLoadIsHeld() async {
        while olderContinuation == nil {
            await Task.yield()
        }
    }

    func resolveOlderLoad(_ outcome: SupersededLoadOutcome) {
        guard let continuation = olderContinuation else { return }
        olderContinuation = nil
        switch outcome {
        case .success:
            continuation.resume(returning: olderSettings)
        case .failure:
            continuation.resume(throwing: SettingsPersistenceFailure.offline)
        case .cancellation:
            continuation.resume(throwing: CancellationError())
        }
    }
}

@MainActor
private final class HeldSettingsPermissionManager: NotificationPermissionManaging {
    private var continuation: CheckedContinuation<NotificationPermissionState, Never>?

    func currentState() async -> NotificationPermissionState {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func requestAuthorization() async throws -> Bool {
        false
    }

    func cancelAllNotifications() {}

    func waitUntilPermissionReadIsHeld() async {
        while continuation == nil {
            await Task.yield()
        }
    }

    func releasePermission(_ state: NotificationPermissionState) {
        continuation?.resume(returning: state)
        continuation = nil
    }
}

private actor HeldNotificationReconciliationPersistence: SettingsPersistenceProtocol {
    private let olderSettings: StudySettingsSnapshot
    private let newerSettings: StudySettingsSnapshot
    private var durableSettings: StudySettingsSnapshot
    private var loadCount = 0
    private var saveCount = 0
    private var reconciliationSaveIsHeld = false

    init(
        olderSettings: StudySettingsSnapshot,
        newerSettings: StudySettingsSnapshot
    ) {
        self.olderSettings = olderSettings
        self.newerSettings = newerSettings
        durableSettings = olderSettings
    }

    func loadStudySettings() async throws -> StudySettingsSnapshot {
        loadCount += 1
        if loadCount == 1 {
            return olderSettings
        }
        durableSettings = newerSettings
        return newerSettings
    }

    func saveStudySettings(_ settings: StudySettingsSnapshot) async throws {
        saveCount += 1
        if saveCount == 1 {
            reconciliationSaveIsHeld = true
            defer { reconciliationSaveIsHeld = false }
            try await Task.sleep(nanoseconds: UInt64.max)
            durableSettings = settings
            return
        }
        throw SettingsPersistenceFailure.server
    }

    func waitUntilReconciliationSaveIsHeld() async {
        while !reconciliationSaveIsHeld {
            await Task.yield()
        }
    }

    func durableSnapshot() -> StudySettingsSnapshot {
        durableSettings
    }
}

@MainActor
private final class ExtraStudyTestClock {
    var now: Date

    init(now: Date) {
        self.now = now
    }
}

@MainActor
private final class HeldExtraStudySettingsRepository:
    SettingsRepositoryProtocol,
    @unchecked Sendable
{
    private let settings: StudySettingsSnapshot
    private var continuation: CheckedContinuation<StudySettingsSnapshot, Never>?

    init(settings: StudySettingsSnapshot) {
        self.settings = settings
    }

    func loadStudySettings() async -> StudySettingsSnapshot {
        await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func saveStudySettings(_: StudySettingsSnapshot) async {}

    func waitUntilSettingsReadIsHeld() async {
        while continuation == nil {
            await Task.yield()
        }
    }

    func releaseSettingsRead() {
        continuation?.resume(returning: settings)
        continuation = nil
    }
}

@MainActor
private final class ExtraStudyRecoveryRepository: ExtraStudyRepositoryProtocol, @unchecked Sendable {
    private var outcomes: [Result<ExtraStudySnapshot, NetworkError>]
    private let heldAttempts: Set<Int>
    private(set) var fetchCount = 0
    private var currentlyHeldAttempts: Set<Int> = []

    init(
        outcomes: [Result<ExtraStudySnapshot, NetworkError>],
        heldAttempts: Set<Int> = []
    ) {
        self.outcomes = outcomes
        self.heldAttempts = heldAttempts
    }

    func fetchExtraStudy(now _: Date) async throws -> ExtraStudySnapshot {
        fetchCount += 1
        let attempt = fetchCount
        if heldAttempts.contains(attempt) {
            currentlyHeldAttempts.insert(attempt)
            defer { currentlyHeldAttempts.remove(attempt) }
            try await Task.sleep(nanoseconds: UInt64.max)
        }
        guard !outcomes.isEmpty else { return .empty }
        return try outcomes.removeFirst().get()
    }

    func waitUntilAttemptIsHeld(_ attempt: Int) async {
        while !currentlyHeldAttempts.contains(attempt) {
            await Task.yield()
        }
    }
}

@MainActor
private final class ExtraStudyRecoverySessionStore: ExtraStudySessionStoring {
    private(set) var session: ExtraStudySessionSnapshot?
    private(set) var saveCount = 0
    private(set) var clearCount = 0

    init(session: ExtraStudySessionSnapshot) {
        self.session = session
    }

    func loadSession() -> ExtraStudySessionSnapshot? {
        session
    }

    func saveSession(_ session: ExtraStudySessionSnapshot) {
        self.session = session
        saveCount += 1
    }

    func clearSession() {
        session = nil
        clearCount += 1
    }
}

private func makeExtraStudyRecoverySubject(id: Int) -> SubjectSnapshot {
    SubjectSnapshot(
        id: id,
        object: "vocabulary",
        characters: "保存",
        slug: "保存",
        level: 12,
        meanings: [MeaningSnapshot(meaning: "Preservation", primary: true, acceptedAnswer: true)],
        readings: [ReadingSnapshot(reading: "ほぞん", primary: true, acceptedAnswer: true)]
    )
}

private func makeExtraStudyRecoverySnapshot(subject: SubjectSnapshot) -> ExtraStudySnapshot {
    ExtraStudySnapshot(
        recentLessons: [subject],
        recentMistakes: [],
        burnedItems: []
    )
}

private func makeExtraStudySettingsSnapshot(
    voice: PronunciationVoicePreference,
    autoplay: Bool
) -> StudySettingsSnapshot {
    StudySettingsSnapshot(
        pronunciationVoicePreference: voice,
        lessonAudioAutoplay: false,
        reviewAudioAutoplay: false,
        extraStudyAudioAutoplay: autoplay,
        lessonBatchSize: 5,
        maximumDailyLessons: 15,
        interleaveAdvancedLessons: true,
        reviewSRSUpdateIndicator: true,
        reviewPresentationOrder: .shuffled,
        notificationsEnabled: false,
        undoButtonEnabled: true,
        lastSyncDate: nil
    )
}

private func makeExtraStudyRecoverySession(
    subject: SubjectSnapshot,
    answer: String,
    mode: ExtraStudyMode = .recentLessons
) -> ExtraStudySessionSnapshot {
    ExtraStudySessionSnapshot(
        phase: .active,
        modeRawValue: mode.rawValue,
        queueSubjectIDs: [subject.id],
        queueSubjects: [ExtraStudySessionSubject(subject: subject)],
        currentIndex: 0,
        questionType: .meaning,
        feedback: .none,
        userAnswer: answer,
        completedQuestionCount: 0,
        completedSubjectCount: 0,
        pronunciationSelectionSeed: 42
    )
}

private actor CancellableSettingsLoadPersistence: SettingsPersistenceProtocol {
    private let settings: StudySettingsSnapshot
    private let heldAttempts: Set<Int>
    private var loadCount = 0
    private var currentlyHeldAttempts: Set<Int> = []

    init(settings: StudySettingsSnapshot, heldAttempts: Set<Int>) {
        self.settings = settings
        self.heldAttempts = heldAttempts
    }

    func loadStudySettings() async throws -> StudySettingsSnapshot {
        loadCount += 1
        let attempt = loadCount
        if heldAttempts.contains(attempt) {
            currentlyHeldAttempts.insert(attempt)
            defer { currentlyHeldAttempts.remove(attempt) }
            try await Task.sleep(nanoseconds: UInt64.max)
        }
        return settings
    }

    func saveStudySettings(_: StudySettingsSnapshot) async throws {}

    func waitUntilAttemptIsHeld(_ attempt: Int) async {
        while !currentlyHeldAttempts.contains(attempt) {
            await Task.yield()
        }
    }
}

private actor RecordingSettingsPersistence: SettingsPersistenceProtocol {
    private var settings: StudySettingsSnapshot
    private var attempts: [StudySettingsSnapshot] = []
    private var loadFailures: [SettingsPersistenceFailure]
    private var loadFailureByAttempt: [Int: SettingsPersistenceFailure]
    private var saveFailures: [SettingsPersistenceFailure]
    private var saveFailureByAttempt: [Int: SettingsPersistenceFailure]
    private var loads = 0
    private var shouldHoldFirstLoad: Bool
    private var holdLoadAttempts: Set<Int>
    private var shouldHoldFirstSave: Bool
    private var heldLoadContinuation: CheckedContinuation<Void, Never>?
    private var heldSaveContinuation: CheckedContinuation<Void, Never>?

    init(
        durableSettings: StudySettingsSnapshot,
        loadFailures: [SettingsPersistenceFailure] = [],
        loadFailureByAttempt: [Int: SettingsPersistenceFailure] = [:],
        holdLoadAttempts: Set<Int> = [],
        saveFailures: [SettingsPersistenceFailure] = [],
        saveFailureByAttempt: [Int: SettingsPersistenceFailure] = [:],
        holdFirstLoad: Bool = false,
        holdFirstSave: Bool = false
    ) {
        settings = durableSettings
        self.loadFailures = loadFailures
        self.loadFailureByAttempt = loadFailureByAttempt
        self.saveFailures = saveFailures
        self.saveFailureByAttempt = saveFailureByAttempt
        shouldHoldFirstLoad = holdFirstLoad
        self.holdLoadAttempts = holdLoadAttempts
        shouldHoldFirstSave = holdFirstSave
    }

    func loadStudySettings() async throws -> StudySettingsSnapshot {
        loads += 1

        if shouldHoldFirstLoad || holdLoadAttempts.remove(loads) != nil {
            shouldHoldFirstLoad = false
            await withCheckedContinuation { continuation in
                heldLoadContinuation = continuation
            }
        }

        if let scheduledFailure = loadFailureByAttempt.removeValue(forKey: loads) {
            throw scheduledFailure
        }

        if loadFailures.isEmpty == false {
            throw loadFailures.removeFirst()
        }

        return settings
    }

    func replaceDurableSettings(_ settings: StudySettingsSnapshot) {
        self.settings = settings
    }

    func saveStudySettings(_ settings: StudySettingsSnapshot) async throws {
        attempts.append(settings)
        let attemptNumber = attempts.count

        if shouldHoldFirstSave {
            shouldHoldFirstSave = false
            await withCheckedContinuation { continuation in
                heldSaveContinuation = continuation
            }
        }

        if let scheduledFailure = saveFailureByAttempt.removeValue(forKey: attemptNumber) {
            throw scheduledFailure
        }

        if saveFailures.isEmpty == false {
            throw saveFailures.removeFirst()
        }

        self.settings = settings
    }

    func waitUntilFirstSaveIsHeld() async {
        while heldSaveContinuation == nil {
            await Task.yield()
        }
    }

    func waitUntilFirstLoadIsHeld() async {
        while heldLoadContinuation == nil {
            await Task.yield()
        }
    }

    func releaseFirstLoad() {
        heldLoadContinuation?.resume()
        heldLoadContinuation = nil
    }

    func releaseFirstSave() {
        heldSaveContinuation?.resume()
        heldSaveContinuation = nil
    }

    func durableSnapshot() -> StudySettingsSnapshot {
        settings
    }

    func recordedAttempts() -> [StudySettingsSnapshot] {
        attempts
    }

    func loadAttemptCount() -> Int {
        loads
    }
}

@MainActor
private final class SettingsSaveNotificationManager: NotificationPermissionManaging {
    private(set) var state: NotificationPermissionState
    private(set) var requestAuthorizationCallCount = 0
    private(set) var cancelAllCallCount = 0
    private let requestAuthorizationFails: Bool

    init(
        state: NotificationPermissionState,
        requestAuthorizationFails: Bool = false
    ) {
        self.state = state
        self.requestAuthorizationFails = requestAuthorizationFails
    }

    func currentState() async -> NotificationPermissionState {
        state
    }

    func requestAuthorization() async throws -> Bool {
        requestAuthorizationCallCount += 1
        if requestAuthorizationFails {
            throw SettingsPersistenceFailure.unknown
        }
        return state == .authorized
    }

    func cancelAllNotifications() {
        cancelAllCallCount += 1
    }

    func updateState(_ state: NotificationPermissionState) {
        self.state = state
    }
}

@MainActor
private final class HeldNotificationRefreshManager: NotificationPermissionManaging {
    private let initialState: NotificationPermissionState
    private var stateReadCount = 0
    private var heldRefreshContinuation: CheckedContinuation<NotificationPermissionState, Never>?
    private(set) var requestAuthorizationCallCount = 0
    private(set) var cancelAllCallCount = 0

    init(initialState: NotificationPermissionState) {
        self.initialState = initialState
    }

    func currentState() async -> NotificationPermissionState {
        stateReadCount += 1
        guard stateReadCount == 2 else { return initialState }
        return await withCheckedContinuation { continuation in
            heldRefreshContinuation = continuation
        }
    }

    func requestAuthorization() async throws -> Bool {
        requestAuthorizationCallCount += 1
        throw SettingsPersistenceFailure.unknown
    }

    func cancelAllNotifications() {
        cancelAllCallCount += 1
    }

    func waitUntilRefreshIsHeld() async {
        while heldRefreshContinuation == nil {
            await Task.yield()
        }
    }

    func releaseHeldRefresh(with state: NotificationPermissionState) {
        heldRefreshContinuation?.resume(returning: state)
        heldRefreshContinuation = nil
    }
}

@MainActor
private final class HeldNotificationAuthorizationRequestManager: NotificationPermissionManaging {
    private var requestContinuation: CheckedContinuation<Bool, Never>?
    private(set) var currentStateCallCount = 0
    private(set) var requestAuthorizationCallCount = 0
    private(set) var cancelAllCallCount = 0

    func currentState() async -> NotificationPermissionState {
        currentStateCallCount += 1
        return .notRequested
    }

    func requestAuthorization() async throws -> Bool {
        requestAuthorizationCallCount += 1
        return await withCheckedContinuation { continuation in
            requestContinuation = continuation
        }
    }

    func cancelAllNotifications() {
        cancelAllCallCount += 1
    }

    func waitUntilRequestIsHeld() async {
        while requestContinuation == nil {
            await Task.yield()
        }
    }

    func releaseRequest(granted: Bool) {
        requestContinuation?.resume(returning: granted)
        requestContinuation = nil
    }
}

@MainActor
private final class HeldNotificationPostRequestStateManager: NotificationPermissionManaging {
    private var stateReadContinuation: CheckedContinuation<NotificationPermissionState, Never>?
    private(set) var currentStateCallCount = 0
    private(set) var requestAuthorizationCallCount = 0
    private(set) var cancelAllCallCount = 0

    func currentState() async -> NotificationPermissionState {
        currentStateCallCount += 1
        guard currentStateCallCount == 2 else { return .notRequested }
        return await withCheckedContinuation { continuation in
            stateReadContinuation = continuation
        }
    }

    func requestAuthorization() async throws -> Bool {
        requestAuthorizationCallCount += 1
        return true
    }

    func cancelAllNotifications() {
        cancelAllCallCount += 1
    }

    func waitUntilStateReadIsHeld() async {
        while stateReadContinuation == nil {
            await Task.yield()
        }
    }

    func releaseStateRead(with state: NotificationPermissionState) {
        stateReadContinuation?.resume(returning: state)
        stateReadContinuation = nil
    }
}
