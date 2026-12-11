import Foundation

/// A common word combination shown for one grammatical usage pattern.
public struct UsageCombination: Sendable, Hashable {
    public let japanese: String
    public let meaning: String

    public init(japanese: String, meaning: String) {
        self.japanese = japanese
        self.meaning = meaning
    }
}

/// A grammatical vocabulary pattern and its official common combinations.
public struct UsagePattern: Sendable, Hashable, Identifiable {
    public let name: String
    public let combinations: [UsageCombination]

    public init(name: String, combinations: [UsageCombination]) {
        self.name = name
        self.combinations = combinations
    }

    public var id: String { name }
}
