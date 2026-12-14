import Foundation
import Testing
import WaniKaniCore
@testable import WaniKani

extension ReviewWrapUpBatchTests {
    @Test(arguments: [0, 2], [1, 5])
    func legacyRemainingBoundarySurvivesUpgrade(completedQuestions: Int, remainingCount: Int) async throws {
        configureSubjects(count: 12, hasReadings: true)
        let original = makeSUT()
        await original.load()
        for _ in 0..<completedQuestions { try await answerCorrectlyAndAdvance(original) }
        original.userAnswer = "legacy draft"
        await original.persistVisibleSessionFromView()
        let saved = try #require(repository.reviewSessionSnapshot)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as? [String: Any])
        json["isWrapUpEnabled"] = true
        json["wrapUpRemainingCount"] = remainingCount
        json.removeValue(forKey: "wrapUpAssignmentIDs")
        repository.reviewSessionSnapshot = try JSONDecoder().decode(
            ReviewSessionSnapshot.self, from: JSONSerialization.data(withJSONObject: json)
        )
        let submittedBefore = repository.submitReviewCalls.count
        let pendingBefore = repository.pendingReviews
        let restored = makeSUT(seed: 999, shuffle: true)
        await restored.load()
        #expect(restored.state == .ready)
        #expect(restored.wrapUpRemainingCount == remainingCount)
        #expect(repository.reviewSessionSnapshot?.wrapUpAssignmentIDs?.count == remainingCount)
        #expect(restored.userAnswer == "legacy draft")
        #expect(repository.reviewSessionSnapshot?.currentItem == saved.currentItem)
        #expect(repository.reviewSessionSnapshot?.unseenQueue == saved.unseenQueue)
        #expect(repository.reviewSessionSnapshot?.activeQueue == saved.activeQueue)
        #expect(repository.reviewSessionSnapshot?.queueRandomState == saved.queueRandomState)
        let selected = Set(try #require(repository.reviewSessionSnapshot?.wrapUpAssignmentIDs))
        for _ in 0..<24 where restored.navigateToTab == nil {
            try await answerCorrectlyAndAdvance(restored)
        }
        #expect(restored.navigateToTab == .dashboard)
        #expect(repository.submitReviewCalls.count == submittedBefore + remainingCount)
        #expect(repository.pendingReviews == pendingBefore.filter { !selected.contains($0.key) })
    }
}
