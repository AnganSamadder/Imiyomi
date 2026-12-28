import SwiftUI
import WaniKaniCore

@MainActor
struct ReviewSessionSizeSheet: View {
    let setup: ReviewSessionSetup
    @ObservedObject var viewModel: ReviewSessionViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var choice: Int?
    @State private var customCount: String
    @FocusState private var editingCustom: Bool
    @State private var saveFailed = false

    init(setup: ReviewSessionSetup, viewModel: ReviewSessionViewModel) {
        self.setup = setup
        self.viewModel = viewModel
        let initial = viewModel.sessionSize?.selected ?? setup.available
        let preset = initial == setup.available || [10, 25].contains(initial)
        _choice = State(initialValue: preset ? initial : nil)
        _customCount = State(initialValue: preset ? "" : String(initial))
    }

    private var count: Int? {
        guard let value = choice ?? Int(customCount), (1...setup.available).contains(value) else { return nil }
        return value
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    option("All \(setup.available) subjects", count: setup.available)
                    ForEach([10, 25].filter { $0 < setup.available }, id: \.self) { amount in
                        option("\(amount) subjects", count: amount)
                    }
                    LabeledContent("Custom") {
                        TextField("Custom subject count", text: $customCount, prompt:
                            Text("1–\(setup.available)").foregroundColor(AppTheme.secondaryText(for: colorScheme))
                        )
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($editingCustom)
                            .accessibilityLabel("Custom subject count")
                            .accessibilityIdentifier("review-size-custom")
                            .onChange(of: editingCustom) { _, focused in
                                if focused { choice = nil }
                            }
                    }
                    // At larger text sizes the label and field stack within a single focus frame.
                    .contentShape(Rectangle())
                    .onTapGesture { editingCustom = true }
                } header: {
                    Text("This session")
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                } footer: {
                    Group {
                        if count == setup.available {
                            Text("Review every due subject. Meaning and reading count together.")
                        } else if let count {
                            Text("\(count) of \(setup.available) subjects. Meaning and reading count together. The rest stay due.")
                        } else {
                            Text("Enter a whole number from 1 to \(setup.available).")
                        }
                    }
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            }
            .navigationTitle("Session size")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .tint(Color.primary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", systemImage: "checkmark") {
                        guard let count else { return }
                        Task {
                            if await viewModel.applySessionSize(count, to: setup) {
                                dismiss()
                            } else {
                                saveFailed = true
                            }
                        }
                    }
                    .labelStyle(.iconOnly)
                    .tint(Color.primary)
                    .disabled(count == nil)
                    .accessibilityIdentifier("review-size-apply")
                    .accessibilityHint("Apply this size and return to Reviews")
                }
            }
            .alert("Couldn’t save session size", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.sessionPersistenceNotice ?? "Check the review queue and try again.")
            }
        }
        .disabled(viewModel.isSubmitting)
        .interactiveDismissDisabled(viewModel.isSubmitting)
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
        .presentationDetents([.large])
    }

    private func option(_ title: String, count: Int) -> some View {
        Button {
            editingCustom = false
            customCount = ""
            choice = count
        } label: {
            HStack {
                Text(title)
                    .foregroundStyle(Color.primary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 3)
                Spacer()
                Image(systemName: "checkmark")
                    .opacity(choice == count ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(choice == count ? .isSelected : [])
        .accessibilityIdentifier("review-size-\(count)")
    }
}
