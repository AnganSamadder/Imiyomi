import SwiftUI
import UIKit

/// A raw-string editor for Community's iOS 17 selection/insertion contract.
/// Draft persistence and write permissions belong to the caller's binding.
@MainActor
struct CommunityRawBodyEditor: View {
    @Binding var text: String
    @Binding var isFocused: Bool
    let isEditable: Bool
    let documentID: String
    let minimumHeight: CGFloat
    let editorLabel: String
    let editorHint: String
    let editorIdentifier: String
    let insertionIdentifier: String

    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .body) private var lineHeight: CGFloat = 24
    @StateObject private var controller = CommunityRawBodyEditorController()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CommunityRawTextView(
                text: $text,
                isFocused: $isFocused,
                isEditable: isEditable,
                documentID: documentID,
                editorLabel: editorLabel,
                editorHint: editorHint,
                editorIdentifier: editorIdentifier,
                controller: controller
            )
            .frame(height: max(minimumHeight, lineHeight * 6))

            Button {
                controller.coordinator?.insertSpoiler()
            } label: {
                Label("Insert spoiler", systemImage: "eye.slash")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
            .buttonStyle(.bordered)
            .foregroundStyle(.primary)
            .disabled(!isEditable || controller.isComposing)
            .accessibilityHint("Wraps the selected text in spoiler tags. Does not post or save to Community.")
            .accessibilityIdentifier(insertionIdentifier)

            Text(controller.message ?? "Select text to wrap in spoiler tags, or place the cursor to insert an empty pair. Nothing is posted.")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: isEditable) { _, editable in
            if !editable {
                controller.isComposing = false
                isFocused = false
            }
        }
        .onChange(of: documentID) {
            controller.isComposing = false
            controller.message = nil
        }
    }
}

@MainActor
private final class CommunityRawBodyEditorController: ObservableObject {
    weak var coordinator: CommunityRawTextView.Coordinator?
    @Published var isComposing = false
    @Published var message: String?

    func explain(_ message: String) {
        self.message = message
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}

@MainActor
private struct CommunityRawTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let isEditable: Bool
    let documentID: String
    let editorLabel: String
    let editorHint: String
    let editorIdentifier: String
    let controller: CommunityRawBodyEditorController

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.backgroundColor = .clear
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.textColor = .label
        view.isScrollEnabled = true
        view.keyboardDismissMode = .interactive
        view.allowsEditingTextAttributes = false
        view.dataDetectorTypes = []
        view.autocapitalizationType = .sentences
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.text = text
        view.delegate = context.coordinator
        // SwiftUI's keyboard toolbar is associated with its own focused inputs.
        // This UIKit responder needs its own dismissal control on iOS 17+.
        view.inputAccessoryView = context.coordinator.makeKeyboardToolbar()
        context.coordinator.textView = view
        controller.coordinator = context.coordinator
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.update(parent: self, view: view)
    }

    static func dismantleUIView(_ view: UITextView, coordinator: Coordinator) {
        view.delegate = nil
        coordinator.textView = nil
        if coordinator.parent.controller.coordinator === coordinator {
            coordinator.parent.controller.coordinator = nil
        }
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: CommunityRawTextView
        weak var textView: UITextView?
        private var isSynchronizing = false
        private var hasUserSelection = false

        init(parent: CommunityRawTextView) { self.parent = parent }

        func makeKeyboardToolbar() -> UIToolbar {
            let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 0, height: 44))
            toolbar.autoresizingMask = .flexibleWidth
            let done = UIBarButtonItem(
                title: "Done", style: .plain,
                target: self, action: #selector(dismissKeyboard)
            )
            done.accessibilityIdentifier = "community-body-keyboard-done"
            toolbar.items = [
                UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
                done
            ]
            return toolbar
        }

        @objc private func dismissKeyboard() {
            parent.isFocused = false
            textView?.resignFirstResponder()
        }

        func update(parent: CommunityRawTextView, view: UITextView) {
            let changedDocument = self.parent.documentID != parent.documentID
            self.parent = parent
            isSynchronizing = true
            defer { isSynchronizing = false }
            view.isEditable = parent.isEditable
            view.isSelectable = true
            view.accessibilityLabel = parent.editorLabel
            view.accessibilityHint = parent.editorHint
            view.accessibilityIdentifier = parent.editorIdentifier
            if changedDocument || !sameRawText(view.text, parent.text) {
                view.text = parent.text
                view.undoManager?.removeAllActions()
                hasUserSelection = false
            }
            if parent.isFocused && parent.isEditable && !view.isFirstResponder {
                view.becomeFirstResponder()
            } else if (!parent.isFocused || !parent.isEditable) && view.isFirstResponder {
                view.resignFirstResponder()
            }
        }

        func textViewShouldBeginEditing(_ textView: UITextView) -> Bool { parent.isEditable }

        func textViewDidBeginEditing(_ textView: UITextView) {
            hasUserSelection = true
            if !isSynchronizing && !parent.isFocused { parent.isFocused = true }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if !isSynchronizing && parent.isFocused { parent.isFocused = false }
            updateComposition(textView)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isSynchronizing else { return }
            if textView.isFirstResponder { hasUserSelection = true }
            updateComposition(textView)
        }

        func textViewDidChange(_ textView: UITextView) {
            guard !isSynchronizing else { return }
            parent.text = textView.text
            // A frozen/quarantined draft may reject a UIKit edit or an undo.
            // Never let the displayed text become a second source of truth.
            if !sameRawText(textView.text, parent.text) {
                isSynchronizing = true
                textView.text = parent.text
                textView.undoManager?.removeAllActions()
                hasUserSelection = false
                isSynchronizing = false
            }
            updateComposition(textView)
        }

        func insertSpoiler() {
            guard let textView, parent.isEditable else { return }
            guard textView.markedTextRange == nil else {
                parent.controller.explain("Finish composing the current text before inserting spoiler tags.")
                return
            }
            guard sameRawText(textView.text, parent.text),
                  hasUserSelection || parent.text.isEmpty,
                  let selectedRange = singleSelection(in: textView),
                  let edit = CommunitySpoilerInsertion.inserting(
                    in: parent.text,
                    selection: .init(text: textView.text, range: selectedRange)
                  ) else {
                parent.isFocused = true
                textView.becomeFirstResponder()
                parent.controller.explain("Place the cursor or select one continuous range of text, then insert spoiler tags.")
                return
            }

            // Check setter authority before changing UIKit. This command has no
            // access to a submit action, recorder, repository or draft store.
            parent.text = edit.text
            guard sameRawText(parent.text, edit.text) else {
                parent.controller.explain("This draft cannot be changed in its current state.")
                return
            }

            isSynchronizing = true
            parent.isFocused = true
            textView.becomeFirstResponder()
            setSelection(selectedRange, in: textView)
            let undoManager = textView.undoManager
            undoManager?.beginUndoGrouping()
            textView.insertText(edit.replacementText)
            undoManager?.setActionName("Insert Spoiler")
            undoManager?.endUndoGrouping()
            // Keep binding authority if UIKit cannot perform the native edit.
            if !sameRawText(textView.text, parent.text) {
                textView.text = parent.text
                undoManager?.removeAllActions()
            }
            setSelection(edit.selection, in: textView)
            textView.scrollRangeToVisible(edit.selection)
            hasUserSelection = true
            isSynchronizing = false
            parent.controller.message = nil
            updateComposition(textView)
        }

        private func singleSelection(in view: UITextView) -> NSRange? {
            guard view.selectedTextRange != nil else { return nil }
            if #available(iOS 26.0, *) {
                let ranges = view.selectedRanges
                return ranges.count == 1 ? ranges.first : nil
            }
            return view.selectedRange
        }

        private func setSelection(_ range: NSRange, in view: UITextView) {
            if #available(iOS 26.0, *) {
                view.selectedRanges = [range]
            } else {
                view.selectedRange = range
            }
        }

        private func updateComposition(_ view: UITextView) {
            guard !isSynchronizing else { return }
            let isComposing = view.markedTextRange != nil
            if parent.controller.isComposing != isComposing {
                parent.controller.isComposing = isComposing
            }
        }

        private func sameRawText(_ lhs: String, _ rhs: String) -> Bool {
            lhs.utf16.elementsEqual(rhs.utf16)
        }
    }
}
