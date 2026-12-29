import Foundation
import WaniKaniCore

/// In memory only. A graded mistake can confirm one pair, even if the sheet is reopened.
struct ExtraStudyMixUpHistory {
    private struct Pair: Hashable {
        let first: Int
        let second: Int
        let kind: AnswerChecker.QuestionKind

        init(_ query: ExtraStudyMixUp, _ otherID: Int) {
            first = min(query.prompt.id, otherID)
            second = max(query.prompt.id, otherID)
            kind = query.kind
        }
    }

    private var counts: [Pair: Int] = [:]
    private(set) var mistakeID = UUID()
    private var recorded = false

    mutating func beginMistake() {
        mistakeID = UUID()
        recorded = false
    }

    mutating func record(_ query: ExtraStudyMixUp, matchID: Int) {
        guard !recorded else { return }
        counts[Pair(query, matchID), default: 0] += 1
        recorded = true
    }

    func count(_ query: ExtraStudyMixUp, matchID: Int) -> Int {
        counts[Pair(query, matchID), default: 0]
    }

    func ranked(_ alternatives: [ExtraStudyMixUp.Item], for query: ExtraStudyMixUp) -> [ExtraStudyMixUp.Item] {
        // Keep the catalog order for ties, including all unconfirmed or one-off matches.
        alternatives.sorted {
            max(1, count(query, matchID: $0.id)) > max(1, count(query, matchID: $1.id))
        }
    }
}
