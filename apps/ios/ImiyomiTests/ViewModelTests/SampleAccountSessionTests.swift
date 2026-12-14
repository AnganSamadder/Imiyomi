import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class SampleAccountSessionTests: XCTestCase {
    func testCredentialsRequestsAndRemindersStayUnavailable() async {
        let sample = SampleAccountSession(colorTheme: .imiyomi)
        let auth = sample.authentication
        XCTAssertEqual(sample.container.runtimeDependencyMode, .sample)
        XCTAssertNil(sample.container.studyReminders)
        XCTAssertEqual(auth.loginDisposition(for: "example"), .unavailable)
        XCTAssertEqual(auth.login(apiKey: "example"), .failed(.credentialSave))
        XCTAssertFalse(auth.isAuthenticated)
        XCTAssertNil(auth.apiToken)
        XCTAssertEqual(auth.accountRevision, 0)
        XCTAssertEqual(auth.logout(), .signedOut)
        do {
            try await SampleAccountTransport().validate(apiToken: "example")
            XCTFail("The sample must never validate a token.")
        } catch {
            XCTAssertEqual(error as? NetworkError, .requestBlockedByPolicy)
        }

        let client = sample.container.makeExternalEffectsNetworkClient()
        for method in [HTTPMethod.get, .post, .put, .delete] {
            do {
                let _: String = try await client.request(Endpoint(path: "/sample", method: method))
                XCTFail("A sample request was allowed.")
            } catch {
                XCTAssertEqual(error as? NetworkError, .requestBlockedByPolicy)
            }
        }
        await sample.close()
    }

    func testExitDrainsReviewAndReopeningDiscardsEditsAndNavigation() async throws {
        let sample = SampleAccountSession(colorTheme: .imiyomi)
        let active = try XCTUnwrap(sample.effects.activeScope)
        let store = sample.container.study
        let id = try XCTUnwrap(store.reviewAssignments.first?.subjectID)
        XCTAssertNotNil(sample.activation)
        XCTAssertEqual(sample.navigation.activeAccountScope, sample.id.uuidString)
        _ = try await store.upsertStudyMaterial(
            subjectID: id, meaningNote: "Summit", readingNote: nil, meaningSynonyms: ["peak"]
        )
        sample.container.saveLessonContentReplayPosition(subjectID: id, orderedSubjectIDs: [id])
        sample.theme.colorTheme = .matcha
        sample.theme.themeMode = .dark
        await active.viewModel.load()
        XCTAssertNotNil(active.viewModel.prompt)
        await sample.close()
        XCTAssertTrue(active.viewModel.areAccountEffectsClosed)
        XCTAssertNil(sample.effects.activeScope)
        XCTAssertNil(sample.navigation.activeAccountScope)
        XCTAssertNil(sample.container.restoredLessonContentReplaySubjectID(orderedSubjectIDs: [id]))

        let fresh = SampleAccountSession(colorTheme: .imiyomi)
        XCTAssertNotEqual(fresh.id, sample.id)
        XCTAssertNotNil(fresh.effects.activeScope)
        XCTAssertEqual(fresh.theme.colorTheme, .imiyomi)
        XCTAssertEqual(fresh.theme.themeMode, .system)
        let material = try await fresh.container.study.fetchStudyMaterial(subjectID: id)
        XCTAssertNil(material)
        XCTAssertNil(fresh.container.restoredLessonContentReplaySubjectID(orderedSubjectIDs: [id]))
        XCTAssertEqual(fresh.container.study.reviewAssignments.map(\.subjectID), [id])
        await fresh.close()
    }
}
