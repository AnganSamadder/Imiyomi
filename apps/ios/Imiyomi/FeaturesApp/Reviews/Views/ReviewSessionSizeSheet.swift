import SwiftUI
import WaniKaniCore

@MainActor
struct ReviewSessionSizeSheet: View {
    let setup: ReviewSessionSetup
    @ObservedObject var viewModel: ReviewSessionViewModel
    @Environment(\.dismiss) private var dismiss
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
                        TextField("1–\(setup.available)", text: $customCount)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .focused($editingCustom)
                            .accessibilityLabel("Custom subject count")
                            .accessibilityIdentifier("review-size-custom")
                            .onChange(of: editingCustom) { _, focused in
                                if focused { choice = nil }
                            }
                    }
                } header: {
                    Text("This session")
                } footer: {
                    if count == setup.available {
                        Text("Review every due subject. Meaning and reading count together.")
                    } else if let count {
                        Text("\(count) of \(setup.available) subjects. Meaning and reading count together. The rest stay due.")
                    } else {
                        Text("Enter a whole number from 1 to \(setup.available).")
                    }
                }
            }
            .navigationTitle("Session size")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        guard let count else { return }
                        Task {
                            if await viewModel.applySessionSize(count, to: setup) {
                                dismiss()
                            } else {
                                saveFailed = true
                            }
                        }
                    }
                    .disabled(count == nil)
                    .accessibilityIdentifier("review-size-apply")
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
        .presentationDetents([.medium, .large])
    }

    private func option(_ title: String, count: Int) -> some View {
        Button {
            editingCustom = false
            customCount = ""
            choice = count
        } label: {
            HStack {
                Text(title).foregroundStyle(.primary)
                Spacer()
                if choice == count { Image(systemName: "checkmark").accessibilityHidden(true) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(choice == count ? .isSelected : [])
        .accessibilityIdentifier("review-size-\(count)")
    }
}
