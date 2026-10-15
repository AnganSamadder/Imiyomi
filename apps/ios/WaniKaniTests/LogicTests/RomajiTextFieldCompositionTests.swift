import XCTest
import Testing
import SwiftUI
import UIKit
@testable import WaniKani
@testable import WaniKaniCore

@MainActor
final class RomajiTextFieldCompositionTests: XCTestCase {
    func test_longDraft_keepsNativeEditorWithinAvailableWidth() {
        let draft = "コウっ" + String(repeating: "カ", count: 20)
        let content = VStack(alignment: .leading, spacing: 10) {
            Text("Reading")
            RomajiTextField(
                text: .constant(draft), placeholder: "Reading",
                targetScript: .katakana, onDismiss: {}
            )
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 10)
            .padding(.horizontal, 12)
        }
        .padding(32)
        let host = UIHostingController(rootView: content)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return XCTFail("The fixture test host must have a window scene.")
        }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        window.layoutIfNeeded()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()

        func textField(in view: UIView) -> UITextField? {
            if let field = view as? UITextField { return field }
            return view.subviews.lazy.compactMap { textField(in: $0) }.first
        }
        guard let field = textField(in: host.view) else {
            return XCTFail("The hosted reading input must contain the real native editor.")
        }
        let frame = field.convert(field.bounds, to: host.view)
        XCTAssertEqual(host.view.bounds.width, 402, accuracy: 0.5)
        XCTAssertEqual(field.text, draft)
        XCTAssertGreaterThan(frame.width, 0)
        XCTAssertGreaterThan(frame.height, 0)
        XCTAssertGreaterThanOrEqual(frame.height, field.intrinsicContentSize.height)
        XCTAssertGreaterThanOrEqual(frame.minX, 32)
        XCTAssertLessThanOrEqual(frame.maxX, host.view.bounds.maxX - 32)
    }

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

@MainActor
struct RomajiTextFieldKeyboardToolbarTests {
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func test_keyboardToolbar_lightAndDark_useOpaqueGrayInEveryBarState(style: UIUserInterfaceStyle) throws {
        let bridge = RomajiTextField(
            text: .constant(""), placeholder: "Reading", targetScript: .hiragana, onDismiss: {}
        )
        let coordinator = bridge.makeCoordinator()
        let toolbar = coordinator.makeKeyboardToolbar()
        let traits = UITraitCollection(userInterfaceStyle: style)
        let expectedColor = (style == .dark ? UIColor.systemGray5 : .systemGray4).resolvedColor(with: traits)

        #expect(toolbar.isTranslucent == false)
        let backgroundColor = try #require(toolbar.backgroundColor).resolvedColor(with: traits)
        #expect(backgroundColor == expectedColor)
        #expect(backgroundColor.cgColor.alpha == 1)

        let appearances: [(String, UIToolbarAppearance?)] = [
            ("standard", toolbar.standardAppearance),
            ("compact", toolbar.compactAppearance),
            ("scroll edge", toolbar.scrollEdgeAppearance),
            ("compact scroll edge", toolbar.compactScrollEdgeAppearance)
        ]
        for (name, configuredAppearance) in appearances {
            let appearance = try #require(configuredAppearance, "Missing \(name) toolbar appearance")
            let color = try #require(appearance.backgroundColor).resolvedColor(with: traits)
            #expect(color == expectedColor, "The \(name) background must match the accessory view")
            #expect(color.cgColor.alpha == 1)
            #expect(appearance.backgroundEffect == nil)
        }
    }

    @Test
    func test_keyboardToolbar_done_dismissesWithoutSubmittingOrEditing() throws {
        var draft = "げn"
        var dismissals = 0
        var submissions = 0
        let bridge = RomajiTextField(
            text: Binding(get: { draft }, set: { draft = $0 }),
            placeholder: "Reading", targetScript: .hiragana,
            onSubmit: { submissions += 1 }, onDismiss: { dismissals += 1 }
        )
        let coordinator = bridge.makeCoordinator()
        let toolbar = coordinator.makeKeyboardToolbar()
        let items = try #require(toolbar.items)
        #expect(items.count == 2)
        let done = try #require(items.last)
        #expect(done.title == "Done")
        #expect(done.accessibilityIdentifier == "reading-keyboard-dismiss")
        let action = try #require(done.action)
        let target = try #require(done.target)

        #expect(UIApplication.shared.sendAction(action, to: target, from: done, for: nil))
        #expect(dismissals == 1)
        #expect(submissions == 0)
        #expect(draft == "げn")
    }
}
