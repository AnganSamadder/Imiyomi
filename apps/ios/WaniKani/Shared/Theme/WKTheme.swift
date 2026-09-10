import SwiftUI

public enum WKColor {
    // MARK: - Brand Colors (Semantic Accents)

    /// Radical - Blue tones
    public static let radical = Color(red: 0.00, green: 0.67, blue: 1.00) // #00AAFF
    public static let radicalBackground = Color(red: 0.00, green: 0.67, blue: 1.00).opacity(0.12)

    /// Kanji - Pink/Magenta tones
    public static let kanji = Color(red: 1.00, green: 0.00, blue: 0.67) // #FF00AA
    public static let kanjiBackground = Color(red: 1.00, green: 0.00, blue: 0.67).opacity(0.12)

    /// Vocabulary - Purple tones
    public static let vocabulary = Color(red: 0.67, green: 0.00, blue: 1.00) // #AA00FF
    public static let vocabularyBackground = Color(red: 0.67, green: 0.00, blue: 1.00).opacity(0.12)

    // MARK: - Semantic Colors

    public static let success = Color(red: 0.20, green: 0.78, blue: 0.35) // #34C759
    public static let warning = Color(red: 1.00, green: 0.80, blue: 0.00) // #FFCC00
    public static let error = Color(red: 1.00, green: 0.27, blue: 0.23) // #FF453A

    // MARK: - Surface Colors (Adaptive)

    public static let surfacePrimary = Color(.systemBackground)
    public static let surfaceSecondary = Color(.secondarySystemBackground)
    public static let surfaceTertiary = Color(.tertiarySystemBackground)
    public static let surfaceGrouped = Color(.systemGroupedBackground)

    // MARK: - Text Colors (Adaptive)

    public static let textPrimary = Color(.label)
    public static let textSecondary = Color(.secondaryLabel)
    public static let textTertiary = Color(.tertiaryLabel)
    public static let textPlaceholder = Color(.placeholderText)

    // MARK: - Border & Separator

    public static let separator = Color(.separator)
    public static let border = Color(.separator).opacity(0.5)

    // MARK: - Helpers

    /// Returns the appropriate color for a subject type
    public static func forSubjectType(_ type: String) -> Color {
        switch type.lowercased() {
        case "radical": return radical
        case "kanji": return kanji
        case "vocabulary", "kana_vocabulary": return vocabulary
        default: return textSecondary
        }
    }

    /// Returns the appropriate background color for a subject type
    public static func backgroundForSubjectType(_ type: String) -> Color {
        switch type.lowercased() {
        case "radical": return radicalBackground
        case "kanji": return kanjiBackground
        case "vocabulary", "kana_vocabulary": return vocabularyBackground
        default: return surfaceSecondary
        }
    }
}
