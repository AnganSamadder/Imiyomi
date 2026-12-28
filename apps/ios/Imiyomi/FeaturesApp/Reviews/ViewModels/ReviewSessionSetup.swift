import Foundation
import WaniKaniCore

/// A sheet can only change the fresh queue it was opened for.
struct ReviewSessionSetup: Identifiable {
    enum Choice: Equatable {
        case all
        case fiveMinutes
        case preset(Int)
        case custom
    }

    struct Subject {
        let assignmentID: Int
        let type: SubjectType
        let level: Int
        let hasReadings: Bool
    }

    let id = UUID()
    private let subjects: [Int: Subject]
    private let orderedIDs: [Int]
    let levels: [Int]
    var filter = ReviewSessionFilter()
    var choice: Choice = .all
    var pace: ReviewSessionPace = .fifteenSeconds
    var available: Int { subjects.count }
    var matchingCount: Int { subjects.values.lazy.filter(filter.includes).count }

    var fiveMinuteCount: Int {
        let eligible = orderedIDs.lazy.compactMap { subjects[$0] }.filter(filter.includes)
        return pace.fiveMinuteCount(in: eligible)
    }

    func counts(customCount: String) -> (matches: Int, suggested: Int, selected: Int?) {
        let matches = matchingCount
        let suggested = fiveMinuteCount
        let requested: Int? = switch choice {
        case .all: matches
        case .fiveMinutes: suggested
        case .preset(let amount): amount
        case .custom: Int(customCount)
        }
        let selected = requested.flatMap { $0 > 0 && $0 <= matches ? $0 : nil }
        return (matches, suggested, selected)
    }

    /// Keep assignment order for estimates. Prefetch can exchange the sides of
    /// a pair in place, so only the live queue can supply the actual questions.
    init(prompts: some Sequence<Subject>) {
        var metadata: [Int: Subject] = [:]
        var ids: [Int] = []
        for prompt in prompts where metadata[prompt.assignmentID] == nil {
            metadata[prompt.assignmentID] = prompt
            ids.append(prompt.assignmentID)
        }
        subjects = metadata
        orderedIDs = ids
        levels = Set(subjects.values.map(\.level)).sorted()
    }

    /// A preferred side can be many prompts away. Exchange only the two slots
    /// so the same operation can restore the shuffle before filters change.
    static func placeFirst<Prompt>(in prompts: inout [Prompt], matching: (Prompt) -> Bool) -> Bool {
        guard let index = prompts.firstIndex(where: matching) else { return false }
        if index != 0 { prompts.swapAt(0, index) }
        return true
    }

    static func restoring<Prompt>(_ excluded: [Int: Prompt], into live: [Prompt]) -> [Prompt] {
        guard !excluded.isEmpty else { return live }
        var remaining = live.makeIterator()
        return (0..<(live.count + excluded.count)).compactMap { excluded[$0] ?? remaining.next() }
    }

    /// Count the first occurrence of each matching assignment. Once the budget
    /// is full, still include every later question for the selected subjects.
    func selection<Prompt>(
        from source: [Prompt], count: Int, assignmentID: KeyPath<Prompt, Int>
    ) -> (ids: Set<Int>, prompts: [Prompt], excluded: [Int: Prompt])? {
        guard count > 0 else { return nil }
        var ids: Set<Int> = []
        var prompts: [Prompt] = []
        var excluded: [Int: Prompt] = [:]
        for (index, prompt) in source.enumerated() {
            let id = prompt[keyPath: assignmentID]
            if ids.count < count, let subject = subjects[id], filter.includes(subject) {
                ids.insert(id)
            }
            if ids.contains(id) {
                prompts.append(prompt)
            } else {
                excluded[index] = prompt
            }
        }
        guard ids.count == count else { return nil }
        return (ids, prompts, excluded)
    }
}

struct ReviewSessionFilter: Equatable {
    enum Kind: String, CaseIterable {
        case all = "All types"
        case radicals = "Radicals"
        case kanji = "Kanji"
        case vocabulary = "Vocabulary"
    }

    var kind: Kind = .all
    var minimumLevel: Int?
    var maximumLevel: Int?

    func includes(_ subject: ReviewSessionSetup.Subject) -> Bool {
        if let minimumLevel, subject.level < minimumLevel { return false }
        if let maximumLevel, subject.level > maximumLevel { return false }
        switch kind {
        case .all: return true
        case .radicals: return subject.type == .radical
        case .kanji: return subject.type == .kanji
        case .vocabulary: return subject.type == .vocabulary || subject.type == .kanaVocabulary
        }
    }
}
