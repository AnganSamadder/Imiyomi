import XCTest
@testable import WaniKani

final class SecureExternalHandoffPolicyTests: XCTestCase {
    @MainActor
    func test_connectedCommunityNeverConstructsReaderOrSessionEvenForDirectRoutes() {
        for route in AppRouteCatalog.all.map(\.route) {
            let connected = CommunityPresentation(mode: .production, initialTab: route) {
                XCTFail("A connected entry must not access the native forum or its account stores.")
                return self.exampleReader()
            }
            XCTAssertNil(connected.reader)
        }

        for route in [AppRoute.dashboard, .settings] {
            let ordinary = CommunityPresentation(mode: .fixture(runID: "ordinary"), initialTab: route) {
                XCTFail("Normal UI fixtures must exercise the same browser handoff as a connected account.")
                return self.exampleReader()
            }
            XCTAssertNil(ordinary.reader)
        }
    }

    @MainActor
    func test_examplesAndExplicitReaderFixtureUseLocalCommunity() {
        let sample = CommunityPresentation(mode: .sample, initialTab: .dashboard, makeReader: exampleReader)
        XCTAssertNotNil(sample.reader)
        #if DEBUG
        let fixture = CommunityPresentation(
            mode: .fixture(runID: "reader"), initialTab: .community, makeReader: exampleReader
        )
        XCTAssertNotNil(fixture.reader)
        XCTAssertFalse(fixture.reader?.hub === sample.reader?.hub)
        #endif
    }

    @MainActor
    private func exampleReader() -> CommunityPresentation.Reader {
        let local = SampleAccountContainer()
        return .init(hub: local.makeCommunityViewModel(), session: local.makeCommunitySessionViewModel())
    }

    func test_catalogDestinations_useExactCredentialFreeHTTPSURLs() throws {
        let expectedURLs: [WaniKaniExternalDestination: String] = [
            .accountSettings: "https://www.wanikani.com/settings/account",
            .apiTokens: "https://www.wanikani.com/settings/personal_access_tokens",
            .appSettings: "https://www.wanikani.com/settings/app",
            .community: "https://community.wanikani.com/",
            .knowledgeGuide: "https://knowledge.wanikani.com/"
        ]

        XCTAssertEqual(Set(expectedURLs.keys), Set(WaniKaniExternalDestination.allCases))

        for (destination, expectedURL) in expectedURLs {
            let url = try XCTUnwrap(SecureExternalHandoffPolicy.url(for: destination))

            XCTAssertEqual(url.absoluteString, expectedURL)
            XCTAssertTrue(SecureExternalHandoffPolicy.isAllowed(url))
            XCTAssertEqual(url.scheme, "https")
            XCTAssertNil(url.user)
            XCTAssertNil(url.password)
            XCTAssertNil(url.port)
        }
    }

    func test_unlistedOrDeceptiveURLs_areRejected() throws {
        let rejectedURLs = [
            "http://www.wanikani.com/settings/account",
            "https://wanikani.com/settings/account",
            "https://www.wanikani.com.evil.example/settings/account",
            "https://user:secret@www.wanikani.com/settings/account",
            "https://www.wanikani.com:443/settings/account",
            "https://www.wanikani.com/review",
            "https://community.wanikani.com/t/private-topic/1"
        ]

        for rawURL in rejectedURLs {
            let url = try XCTUnwrap(URL(string: rawURL))
            XCTAssertFalse(SecureExternalHandoffPolicy.isAllowed(url), rawURL)
        }
    }

    func test_catalogDestinations_haveUniqueAccessibleLabelsAndIdentifiers() {
        let destinations = WaniKaniExternalDestination.allCases

        XCTAssertEqual(Set(destinations.map(\.title)).count, destinations.count)
        XCTAssertEqual(Set(destinations.map(\.accessibilityIdentifier)).count, destinations.count)
        XCTAssertTrue(destinations.allSatisfy { !$0.detail.isEmpty })
    }

    func test_handoffFlow_whenAllowed_startsOnceAndHandlesCompletion() throws {
        let destination = WaniKaniExternalDestination.apiTokens
        let url = try XCTUnwrap(SecureExternalHandoffPolicy.url(for: destination))

        let first = SecureExternalHandoffFlow.begin(
            destination: destination,
            currentState: .idle,
            candidateURL: url
        )
        let duplicate = SecureExternalHandoffFlow.begin(
            destination: destination,
            currentState: first.state,
            candidateURL: url
        )
        let completion = SecureExternalHandoffFlow.complete(
            destination: destination,
            accepted: true,
            currentState: first.state
        )

        XCTAssertEqual(first, .init(state: .opening(destination), urlToOpen: url))
        XCTAssertEqual(duplicate, .init(state: .opening(destination), urlToOpen: nil))
        XCTAssertEqual(completion, .idle)
    }

    func test_handoffFlow_whenBrowserDiscards_showsDestinationSpecificRetryableFailure() throws {
        let destination = WaniKaniExternalDestination.appSettings
        let url = try XCTUnwrap(SecureExternalHandoffPolicy.url(for: destination))
        let opening = SecureExternalHandoffFlow.begin(
            destination: destination,
            currentState: .idle,
            candidateURL: url
        )

        let failed = SecureExternalHandoffFlow.complete(
            destination: destination,
            accepted: false,
            currentState: opening.state
        )
        let retry = SecureExternalHandoffFlow.begin(
            destination: destination,
            currentState: failed,
            candidateURL: url
        )

        XCTAssertEqual(failed, .failed(destination, .unavailable))
        XCTAssertEqual(retry, .init(state: .opening(destination), urlToOpen: url))
    }

    func test_handoffFlow_whenCandidateIsRejected_doesNotReturnURLToOpener() throws {
        let destination = WaniKaniExternalDestination.accountSettings
        let rejectedURL = try XCTUnwrap(URL(string: "https://rejected.invalid/settings/account"))

        let transition = SecureExternalHandoffFlow.begin(
            destination: destination,
            currentState: .idle,
            candidateURL: rejectedURL
        )

        XCTAssertEqual(transition.state, .failed(destination, .policyRejected))
        XCTAssertNil(transition.urlToOpen)
        XCTAssertFalse(transition.state.failureMessage?.contains(rejectedURL.absoluteString) == true)
    }

    func test_handoffFlow_bindsApprovedCandidateToRequestedDestination() throws {
        for destination in WaniKaniExternalDestination.allCases {
            for candidateDestination in WaniKaniExternalDestination.allCases {
                let candidate = try XCTUnwrap(SecureExternalHandoffPolicy.url(for: candidateDestination))
                XCTAssertTrue(SecureExternalHandoffPolicy.isAllowed(candidate))
                for state in [SecureExternalHandoffState.idle, .failed(destination, .unavailable)] {
                    let transition = SecureExternalHandoffFlow.begin(
                        destination: destination,
                        currentState: state,
                        candidateURL: candidate
                    )
                    if destination == candidateDestination {
                        XCTAssertEqual(transition, .init(state: .opening(destination), urlToOpen: candidate))
                    } else {
                        XCTAssertEqual(transition.state, .failed(destination, .policyRejected))
                        XCTAssertNil(transition.urlToOpen)
                    }
                }
            }
        }
    }

    func test_fixtureHandoffDisposition_resolvesHandledDiscardedAndRejectedModes() {
        XCTAssertEqual(FixtureExternalHandoffDisposition.resolve(arguments: []), .handled)
        XCTAssertEqual(
            FixtureExternalHandoffDisposition.resolve(arguments: ["-FixtureExternalHandoffDiscarded"]),
            .discarded
        )
        XCTAssertEqual(
            FixtureExternalHandoffDisposition.resolve(arguments: ["-FixtureExternalHandoffRejected"]),
            .rejected
        )
    }

    func test_subjectDestination_allowsOnlyCredentialFreeOfficialSubjectURLs() throws {
        let allowedURLs = [
            "https://www.wanikani.com/radicals/ground",
            "https://www.wanikani.com/kanji/%E4%B8%80",
            "https://www.wanikani.com/vocabulary/%E4%B8%80%E3%81%A4",
            "https://www.wanikani.com/kana-vocabulary/%E3%81%93%E3%82%93%E3%81%AB%E3%81%A1%E3%81%AF"
        ]
        let rejectedURLs = [
            "http://www.wanikani.com/kanji/%E4%B8%80",
            "https://wanikani.com/kanji/%E4%B8%80",
            "https://www.wanikani.com/kanji",
            "https://www.wanikani.com/kanji/%E4%B8%80/progress",
            "https://www.wanikani.com/kanji/%E4%B8%80?token=secret",
            "https://www.wanikani.com/settings/account"
        ]

        for rawURL in allowedURLs {
            XCTAssertTrue(SubjectExternalHandoffPolicy.isAllowed(try XCTUnwrap(URL(string: rawURL))), rawURL)
        }
        for rawURL in rejectedURLs {
            XCTAssertFalse(SubjectExternalHandoffPolicy.isAllowed(try XCTUnwrap(URL(string: rawURL))), rawURL)
        }
    }

    func test_resurrectionHandoff_allowsOnlyReadOnlyOfficialSubjectPages() throws {
        let readOnlySubjectURL = try XCTUnwrap(URL(string: "https://www.wanikani.com/radicals/beggar"))
        let stateChangingRoute = try XCTUnwrap(
            URL(string: "https://www.wanikani.com/assignments/8766/resurrect")
        )

        XCTAssertTrue(SubjectResurrectionHandoffPolicy.isAllowed(readOnlySubjectURL))
        XCTAssertFalse(SubjectResurrectionHandoffPolicy.isAllowed(stateChangingRoute))
    }
}
