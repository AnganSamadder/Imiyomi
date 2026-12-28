import SwiftUI
import WaniKaniCore

struct ReviewPromptOrderPicker: View {
    @Binding var selection: ReviewPromptOrder
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Review Question Order")
                .accessibilityHidden(true)
            Picker("Review Question Order", selection: $selection) {
                Text("Spaced (Default)").tag(ReviewPromptOrder.spaced)
                Text("Paired, Reading First").tag(ReviewPromptOrder.readingFirst)
                Text("Paired, Meaning First").tag(ReviewPromptOrder.meaningFirst)
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .accessibilityIdentifier("settings-review-question-order")
            Text(selection == .spaced
                ? "Mix readings and meanings across subjects. Changes apply to new sessions."
                : "After a correct answer, the other question comes next. Missed questions return later. Changes apply to new sessions.")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
    }
}
