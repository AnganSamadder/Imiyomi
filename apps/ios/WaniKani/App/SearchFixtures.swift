#if DEBUG
import SwiftUI
import WaniKaniCore

@MainActor
final class SearchFixtureController: ObservableObject {
    let clock: TodayFixtureClock
    private let scenario: AccountFixtureScenario
    @Published private(set) var requestCount = 0
    @Published private(set) var pendingIDs: [Int] = []
    private var pending: [Int: (CheckedContinuation<SubjectSearchResults, Error>, SubjectSearchResults)] = [:]

    init(scenario: AccountFixtureScenario, clock: TodayFixtureClock) {
        self.scenario = scenario
        self.clock = clock
    }
    func repository(token: String) -> any SearchRepositoryProtocol {
        FixtureSearchRepository(controller: self, replacement: token == "fixture-replacement-token")
    }
    func search(_ query: String, replacement: Bool) async throws -> SubjectSearchResults {
        requestCount += 1
        let id = requestCount
        if scenario == .searchCooldown && id == 1 { throw NetworkError.rateLimited(retryAfter: 15) }
        if scenario == .searchFailure && id == 1 { throw NetworkError.noConnection }
        let count = scenario == .searchLarge ? 10_000 : 3
        let corpus = (1...count).map { index in
            SubjectSnapshot(id: index, object: index == 1 ? "radical" : "vocabulary",
                            characters: index == 1 ? nil : "部屋", slug: "room-\(index)", level: 1,
                            meanings: [MeaningSnapshot(meaning: replacement ? "Replacement Room" : "Room",
                                                       primary: true, acceptedAnswer: true)],
                            readings: index == 1 ? [] : [ReadingSnapshot(reading: "へや", primary: true,
                                                                        acceptedAnswer: true, type: nil)])
        }
        let result = try SubjectSearchMatcher.results(in: corpus, query: query)
        if [.searchSuspended, .searchSaveFailure, .searchDeleteFailure].contains(scenario) {
            return try await withCheckedThrowingContinuation { continuation in
                pending[id] = (continuation, result)
                pendingIDs = pending.keys.sorted()
            }
        }
        return result
    }
    func complete(_ id: Int?) {
        guard let id, let (continuation, result) = pending.removeValue(forKey: id) else { return }
        pendingIDs = pending.keys.sorted()
        continuation.resume(returning: result)
    }
}

@MainActor
private final class FixtureSearchRepository: SearchRepositoryProtocol {
    let controller: SearchFixtureController
    let replacement: Bool
    init(controller: SearchFixtureController, replacement: Bool) {
        self.controller = controller
        self.replacement = replacement
    }
    func searchSubjects(query: String) async throws -> [SubjectSnapshot] {
        try await searchSubjectResults(query: query).subjects
    }
    func searchSubjectResults(query: String) async throws -> SubjectSearchResults {
        try await controller.search(query, replacement: replacement)
    }
}

@MainActor
struct SearchFixtureControls: View {
    @ObservedObject var controller: SearchFixtureController
    @ObservedObject var model: SubjectSearchModel
    var body: some View {
        Section("Offline test controls") {
            Text("Search requests: \(controller.requestCount)").accessibilityIdentifier("fixture-search-requests")
            Button("Complete current search") { controller.complete(controller.pendingIDs.last) }
                .disabled(controller.pendingIDs.isEmpty).accessibilityIdentifier("fixture-search-complete")
            Button("Release older search") { controller.complete(controller.pendingIDs.first) }
                .disabled(controller.pendingIDs.isEmpty).accessibilityIdentifier("fixture-search-release-old")
            Button("Advance test time") {
                controller.clock.advance()
                model.refreshRetryAvailability()
            }.accessibilityIdentifier("fixture-search-advance-time")
        }
    }
}
#endif
