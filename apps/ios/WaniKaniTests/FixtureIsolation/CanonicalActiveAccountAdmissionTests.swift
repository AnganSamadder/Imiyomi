import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

@MainActor
struct CanonicalActiveAccountAdmissionTests {
    @Test(arguments: [
        "-UITestLessonRelationshipParity", "-UITestLessonRelationshipPartial",
        "-UITestLessonRelationshipFailure", "-UITestLessonRelationshipLoading"
    ])
    func legacyRelationshipProbeRetainsItsDedicatedSeed(selector: String) async throws {
        let runID = "active-legacy-relationship-\(UUID().uuidString)"
        defer { RootAppRuntime.disposeFixtureState(runID: runID) }
        let container = try UITestDashboardFixture.makeValidatedContainer(
            for: .activeMidLevel, fixtureScenario: .activeMidLevel,
            fixtureRunID: runID,
            arguments: ["-FixtureAccount", "-FixtureAccountAuthenticated", selector],
            audioAssetProvider: FixtureSilentAudioAssetWriter()
        )
        #expect(container.accountProjection == nil)
        #expect(container.lessonRelatedSubjects.contains { $0.id == 308 })
        #expect(container.browserSubjects.count == 18)
        #expect(container.isolation.snapshot().externalRequests.isEmpty)
    }
}
