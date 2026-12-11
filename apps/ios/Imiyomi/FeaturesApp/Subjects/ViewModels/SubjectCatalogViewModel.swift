import Foundation
import WaniKaniCore

@MainActor
final class SubjectCatalogViewModel: ObservableObject {
    enum SubjectType: String, CaseIterable, Identifiable {
        case all
        case radical
        case kanji
        case vocabulary

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .all: "All Subjects"
            case .radical: "Radicals"
            case .kanji: "Kanji"
            case .vocabulary: "Vocabulary"
            }
        }

        func includes(_ subject: SubjectSnapshot) -> Bool {
            switch self {
            case .all:
                true
            case .vocabulary:
                subject.object == rawValue || subject.object == "kana_vocabulary"
            case .radical, .kanji:
                subject.object == rawValue
            }
        }
    }

    enum State: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(String)
    }

    struct LevelProgress: Equatable {
        let level: Int
        let subjectTypeName: String
        let unlockedCount: Int
        let totalCount: Int

        var summary: String {
            "\(unlockedCount) of \(totalCount) unlocked"
        }

        var accessibilityLabel: String {
            "Level \(level), \(subjectTypeName), \(summary)"
        }
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var subjects: [SubjectSnapshot] = []
    @Published private(set) var lastSyncDate: Date?
    @Published var selectedLevel = 1
    @Published var selectedType: SubjectType = .all

    var visibleSubjects: [SubjectSnapshot] {
        subjects.filter(selectedType.includes)
    }

    var selectedLevelProgress: LevelProgress? {
        guard state == .loaded, !visibleSubjects.isEmpty else { return nil }
        let unlockedCount = visibleSubjects.count { subject in
            guard let catalogState = subject.catalogState else { return false }
            return catalogState != .locked
        }
        return LevelProgress(
            level: selectedLevel,
            subjectTypeName: selectedType.displayName,
            unlockedCount: unlockedCount,
            totalCount: visibleSubjects.count
        )
    }

    func catalogCardReading(for subject: SubjectSnapshot) -> String? {
        switch subject.object {
        case "kanji", "vocabulary", "kana_vocabulary":
            subject.primaryReading
        default:
            nil
        }
    }

    private let repository: SubjectCatalogRepositoryProtocol
    private let clock: DashboardClock
    private var loadGeneration = 0

    init(
        repository: SubjectCatalogRepositoryProtocol,
        clock: DashboardClock = SystemDashboardClock()
    ) {
        self.repository = repository
        self.clock = clock
    }

    var isShowingStaleData: Bool {
        guard !subjects.isEmpty, let lastSyncDate else { return false }
        return clock.currentDate().timeIntervalSince(lastSyncDate) >= 86_400
    }

    func load(level: Int? = nil) async {
        let requestedLevel = level ?? selectedLevel
        selectedLevel = requestedLevel
        loadGeneration += 1
        let generation = loadGeneration
        state = .loading

        do {
            async let syncDate = repository.fetchLastSuccessfulSyncDate()
            let fetchedSubjects = try await repository.fetchSubjects(level: requestedLevel)
            let fetchedSyncDate = await syncDate
            guard ownsLoad(generation: generation, level: requestedLevel) else { return }
            subjects = fetchedSubjects
            lastSyncDate = fetchedSyncDate
            state = fetchedSubjects.isEmpty ? .empty : .loaded
        } catch {
            guard ownsLoad(generation: generation, level: requestedLevel) else { return }
            let fetchedSyncDate = await repository.fetchLastSuccessfulSyncDate()
            guard ownsLoad(generation: generation, level: requestedLevel) else { return }
            lastSyncDate = fetchedSyncDate
            state = .failed(error.localizedDescription)
        }
    }

    private func ownsLoad(generation: Int, level: Int) -> Bool {
        generation == loadGeneration && level == selectedLevel
    }
}
