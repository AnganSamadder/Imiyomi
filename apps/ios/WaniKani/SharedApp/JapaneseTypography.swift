import SwiftUI

extension Text {
    /// Select Japanese glyphs while preserving the surrounding English typesetting and font.
    init(japanese text: String) {
        self.init(JapaneseTypography.applying(to: AttributedString(text)))
    }
}

enum JapaneseTypography {
    /// Keep markup styling and existing language metadata outside Japanese text intact.
    static func applying(to source: AttributedString) -> AttributedString {
        var result = source
        var start: AttributedString.Index?
        for index in source.characters.indices {
            if source.characters[index].unicodeScalars.contains(where: isJapanese) {
                if start == nil { start = index }
            } else if let lowerBound = start {
                result[lowerBound..<index].languageIdentifier = "ja"
                start = nil
            }
        }
        if let start {
            result[start..<source.endIndex].languageIdentifier = "ja"
        }
        return result
    }

    private static func isJapanese(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x2E80...0x30FF, 0x31F0...0x31FF, 0x3400...0x4DBF, 0x4E00...0x9FFF,
             0xF900...0xFAFF, 0xFF61...0xFF9F, 0x1AFF0...0x1AFFF, 0x1B000...0x1B16F,
             0x20000...0x323AF:
            return true
        default:
            return false
        }
    }
}
