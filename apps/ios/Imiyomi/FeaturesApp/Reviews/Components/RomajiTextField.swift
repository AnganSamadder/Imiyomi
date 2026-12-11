import SwiftUI
import UIKit
import WaniKaniCore

/// A text-field bridge that converts every accepted keyboard edit atomically.
///
/// Mutating a SwiftUI `TextField` binding from `onChange` can race a fast sequence
/// of keyboard events and drop trailing romaji. Intercepting each UIKit edit keeps
/// the displayed kana, cursor, and bound answer in one transaction.
/// Callers own focus through `.focused`; the bridge must not also reconcile it.
/// A nil target script preserves meaning input without replacing the native field.
struct RomajiTextField: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let targetScript: RomajiKanaConverter.KanaScript?
    var onSubmit: () -> Void = {}
    var onDismiss: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UITextField {
        let textField = UITextField()
        textField.delegate = context.coordinator
        textField.autocapitalizationType = .none
        textField.autocorrectionType = .no
        textField.keyboardType = .asciiCapable
        textField.returnKeyType = .go
        textField.adjustsFontForContentSizeCategory = true
        textField.font = .preferredFont(forTextStyle: .title3)
        // Long drafts scroll inside the editor instead of widening its SwiftUI container.
        textField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: UIColor.label]
        )
        textField.text = text
        return textField
    }

    func updateUIView(_ textField: UITextField, context: Context) {
        context.coordinator.parent = self
        textField.isEnabled = context.environment.isEnabled
        textField.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: UIColor.label]
        )

        if textField.text != text {
            textField.text = text
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: RomajiTextField

        init(parent: RomajiTextField) {
            self.parent = parent
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            // Swiping the keyboard away must also clear the caller's focus intent.
            parent.onDismiss()
        }

        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            guard textField.isEnabled else { return false }
            let currentText = textField.text ?? ""
            guard let swiftRange = Range(range, in: currentText) else { return false }

            let candidate = currentText.replacingCharacters(in: swiftRange, with: string)
            let candidatePrefix = currentText[..<swiftRange.lowerBound] + string
            let converted = parent.targetScript.map {
                RomajiKanaConverter.convert(candidate, targetScript: $0, finalizeTrailingN: false)
            } ?? candidate
            let convertedPrefix = parent.targetScript.map {
                RomajiKanaConverter.convert(String(candidatePrefix), targetScript: $0, finalizeTrailingN: false)
            } ?? String(candidatePrefix)

            textField.text = converted
            parent.text = converted

            if let cursor = textField.position(
                from: textField.beginningOfDocument,
                offset: convertedPrefix.utf16.count
            ) {
                textField.selectedTextRange = textField.textRange(from: cursor, to: cursor)
            }
            return false
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            parent.onSubmit()
            return false
        }
    }
}

enum ReviewKeyboardAppearance {
    // Sampled from the native keyboard's empty upper edge, not systemGray5.
    // UIKit does not expose the keyboard material as a public color token.
    static let backgroundColor = UIColor { traits in
        let components: (CGFloat, CGFloat, CGFloat)
        if traits.userInterfaceStyle == .dark {
            if #available(iOS 27.0, *) {
                components = (33, 33, 35)
            } else {
                components = (28, 28, 30)
            }
        } else {
            components = (214, 217, 224)
        }
        return UIColor(
            red: components.0 / 255, green: components.1 / 255,
            blue: components.2 / 255, alpha: 1
        )
    }
}
