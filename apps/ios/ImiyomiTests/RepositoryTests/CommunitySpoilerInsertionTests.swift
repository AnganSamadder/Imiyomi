import Foundation
import XCTest
@testable import WaniKani

final class CommunitySpoilerInsertionTests: XCTestCase {
    func test_insertion_selectedUnicode_preservesRawTextAndSelectsOriginalContent() throws {
        let text = "Before 日本語 👩🏽‍💻 answer After"
        let range = (text as NSString).range(of: "日本語 👩🏽‍💻 answer")
        let edit = try XCTUnwrap(CommunitySpoilerInsertion.inserting(
            in: text, selection: .init(text: text, range: range)
        ))
        XCTAssertEqual(edit.text, "Before [spoiler]日本語 👩🏽‍💻 answer[/spoiler] After")
        XCTAssertEqual(edit.replacementText, "[spoiler]日本語 👩🏽‍💻 answer[/spoiler]")
        XCTAssertEqual(edit.selection, NSRange(location: range.location + 9, length: range.length))
    }

    func test_insertion_emptyAndMiddleCaret_placesCaretInsideEmptyTags() throws {
        for (text, location, expected) in [("", 0, "[spoiler][/spoiler]"), ("AB", 1, "A[spoiler][/spoiler]B")] {
            let edit = try XCTUnwrap(CommunitySpoilerInsertion.inserting(
                in: text, selection: .init(text: text, range: NSRange(location: location, length: 0))
            ))
            XCTAssertEqual(edit.text, expected)
            XCTAssertEqual(edit.selection, NSRange(location: location + 9, length: 0))
        }
    }

    func test_insertion_multiline_preservesWhitespaceAndExistingMarkup() throws {
        let text = "Prefix\r\n  [b]日本語[/b]\n\n\tSuffix"
        let selected = "  [b]日本語[/b]\n\n"
        let edit = try XCTUnwrap(CommunitySpoilerInsertion.inserting(
            in: text, selection: .init(text: text, range: (text as NSString).range(of: selected))
        ))
        XCTAssertEqual(edit.text, "Prefix\r\n[spoiler]  [b]日本語[/b]\n\n[/spoiler]\tSuffix")
        XCTAssertEqual((edit.text as NSString).substring(with: edit.selection), selected)
    }

    func test_insertion_staleOrCanonicallyEquivalentText_rejectsSelection() {
        let range = NSRange(location: 0, length: 1)
        XCTAssertNil(CommunitySpoilerInsertion.inserting(
            in: "new", selection: .init(text: "old", range: range)
        ))
        let composed = "é"
        let decomposed = "e\u{301}"
        XCTAssertEqual(composed, decomposed)
        XCTAssertNil(CommunitySpoilerInsertion.inserting(
            in: decomposed, selection: .init(text: composed, range: range)
        ))
    }

    func test_insertion_invalidOrPartialCharacterRanges_rejectsWithoutEdit() {
        let text = "👩🏽‍💻e\u{301}"
        let ranges = [
            NSRange(location: NSNotFound, length: 0),
            NSRange(location: 0, length: Int.max),
            NSRange(location: -1, length: 0),
            NSRange(location: 0, length: -1),
            NSRange(location: 1, length: 0), // UTF-16 surrogate interior
            NSRange(location: 2, length: 0), // emoji grapheme interior
            NSRange(location: text.utf16.count - 1, length: 0), // combining mark
            NSRange(location: text.utf16.count + 1, length: 0)
        ]
        for range in ranges {
            XCTAssertNil(CommunitySpoilerInsertion.inserting(
                in: text, selection: .init(text: text, range: range)
            ), "Unexpected edit for \(range)")
        }
    }

    func test_insertion_repeatedAtReturnedSelection_wrapsContentWithoutToggleGuess() throws {
        let text = "answer"
        let first = try XCTUnwrap(CommunitySpoilerInsertion.inserting(
            in: text, selection: .init(text: text, range: NSRange(location: 0, length: 6))
        ))
        let second = try XCTUnwrap(CommunitySpoilerInsertion.inserting(
            in: first.text, selection: .init(text: first.text, range: first.selection)
        ))
        XCTAssertEqual(second.text, "[spoiler][spoiler]answer[/spoiler][/spoiler]")
        XCTAssertEqual((second.text as NSString).substring(with: second.selection), "answer")
    }
}
