import SwiftUI

extension View {
    /// Study text uses Japanese glyph forms without changing the interface locale or font sizes.
    func japaneseTypesetting() -> some View {
        typesettingLanguage(.explicit(Locale.Language(languageCode: .japanese)))
    }
}
