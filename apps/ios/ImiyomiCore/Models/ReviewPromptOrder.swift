/// Order within a review, independent of the priority of its subject.
public enum ReviewPromptOrder: String, Codable, CaseIterable, Sendable {
    case spaced
    case readingFirst
    case meaningFirst
}
