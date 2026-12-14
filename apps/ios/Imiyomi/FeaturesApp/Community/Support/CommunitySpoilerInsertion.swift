import Foundation

enum CommunitySpoilerInsertion {
    struct Selection: Equatable {
        let text: String
        let range: NSRange
    }

    struct Edit: Equatable {
        let text: String
        let replacementText: String
        let selection: NSRange
    }

    static func inserting(in text: String, selection: Selection) -> Edit? {
        // Swift String equality is canonically equivalent, but a UTF-16 selection
        // belongs to exact code units, not a visually equivalent replacement.
        guard text.utf16.elementsEqual(selection.text.utf16),
              selection.range.location >= 0,
              selection.range.length >= 0,
              selection.range.location <= text.utf16.count,
              selection.range.length <= text.utf16.count - selection.range.location,
              let range = Range(selection.range, in: text),
              isCharacterBoundary(range.lowerBound, in: text),
              isCharacterBoundary(range.upperBound, in: text) else { return nil }

        let opening = "[spoiler]"
        let replacement = opening + text[range] + "[/spoiler]"
        var result = text
        result.replaceSubrange(range, with: replacement)
        return Edit(
            text: result,
            replacementText: replacement,
            selection: NSRange(
                location: selection.range.location + opening.utf16.count,
                length: selection.range.length
            )
        )
    }

    private static func isCharacterBoundary(_ index: String.Index, in text: String) -> Bool {
        index == text.endIndex || text.indices.contains(index)
    }
}
