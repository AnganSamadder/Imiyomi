import XCTest
import SwiftUI
import UIKit
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
final class RomajiTextFieldCompositionTests: XCTestCase {
    func test_keyboardEdit_pendingNSelectionAndUnicodeCaret_stayAtomic() {
        var draft = "😀か\u{3099}n"
        var submissions = 0
        let bridge = RomajiTextField(
            text: Binding(get: { draft }, set: { draft = $0 }),
            placeholder: "Reading", targetScript: .hiragana,
            onSubmit: { submissions += 1 }, onDismiss: {}
        )
        let coordinator = bridge.makeCoordinator()
        let field = UITextField()
        field.text = draft
        XCTAssertFalse(coordinator.textField(
            field, shouldChangeCharactersIn: NSRange(location: draft.utf16.count, length: 0),
            replacementString: "a"
        ))
        XCTAssertEqual(draft, "😀か\u{3099}な")
        let caret = field.selectedTextRange.map { field.offset(from: field.beginningOfDocument, to: $0.start) }
        XCTAssertEqual(caret, draft.utf16.count)

        // Replace the last kana with a new unfinished prefix, then delete it.
        XCTAssertFalse(coordinator.textField(
            field, shouldChangeCharactersIn: NSRange(location: draft.utf16.count - 1, length: 1),
            replacementString: "n"
        ))
        XCTAssertEqual(draft, "😀か\u{3099}n")
        XCTAssertFalse(coordinator.textField(
            field, shouldChangeCharactersIn: NSRange(location: draft.utf16.count - 1, length: 1),
            replacementString: ""
        ))
        XCTAssertEqual(draft, "😀か\u{3099}")
        XCTAssertEqual(submissions, 0)
    }

    func test_keyboardReturn_pendingNAndMeaning_useUnchangedSubmissionBoundary() {
        var draft = "げn"
        var submitted = ""
        let bridge = RomajiTextField(
            text: Binding(get: { draft }, set: { draft = $0 }),
            placeholder: "Reading", targetScript: .hiragana,
            onSubmit: { submitted = draft }, onDismiss: {}
        )
        let field = UITextField()
        field.text = draft
        XCTAssertFalse(bridge.makeCoordinator().textFieldShouldReturn(field))
        XCTAssertEqual(submitted, "げn")
        XCTAssertEqual(RomajiKanaConverter.convert(submitted, targetScript: .hiragana), "げん")

        draft = "N"
        field.text = draft
        let meaning = RomajiTextField(
            text: Binding(get: { draft }, set: { draft = $0 }),
            placeholder: "Meaning", targetScript: nil, onDismiss: {}
        )
        XCTAssertFalse(meaning.makeCoordinator().textField(
            field, shouldChangeCharactersIn: NSRange(location: 1, length: 0), replacementString: "ame"
        ))
        XCTAssertEqual(draft, "Name")
    }
}
