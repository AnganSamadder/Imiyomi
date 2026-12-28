import SwiftUI
import WaniKaniCore

@MainActor
struct ReviewSessionSizeSheet: View {
    private enum Choice: Equatable {
        case all
        case preset(Int)
        case custom
    }

    @State private var setup: ReviewSessionSetup
    @ObservedObject var viewModel: ReviewSessionViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var showingFilters = false
    @State private var choice: Choice
    @State private var customCount: String
    @FocusState private var editingCustom: Bool
    @State private var saveFailed = false

    init(setup: ReviewSessionSetup, viewModel: ReviewSessionViewModel) {
        _setup = State(initialValue: setup)
        self.viewModel = viewModel
        let matches = setup.matchingCount
        let initial = viewModel.sessionSize?.selected ?? matches
        let initialChoice: Choice = if initial == matches {
            .all
        } else if [10, 25].contains(initial) {
            .preset(initial)
        } else {
            .custom
        }
        _choice = State(initialValue: initialChoice)
        _customCount = State(initialValue: initialChoice == .custom ? String(initial) : "")
    }

    var body: some View {
        let matches = setup.matchingCount
        let requested: Int? = switch choice {
        case .all: matches
        case .preset(let amount): amount
        case .custom: Int(customCount)
        }
        let count = requested.flatMap { $0 > 0 && $0 <= matches ? $0 : nil }
        NavigationStack {
            Form {
                ReviewSessionFiltersSection(
                    levels: setup.levels, matchingCount: matches, filter: $setup.filter, isExpanded: $showingFilters
                )
                if matches > 0 {
                    sizeOptions(matches: matches, count: count)
                }
            }
            .onChange(of: showingFilters) { _, _ in editingCustom = false }
            .onChange(of: setup.filter) { _, _ in editingCustom = false }
            .onChange(of: matches) { _, current in
                if case .preset(let amount) = choice, amount >= current {
                    customCount = String(amount)
                    choice = .custom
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

    private func sizeOptions(matches: Int, count: Int?) -> some View {
        Section {
            option(matches == 1 ? "1 subject" : "All \(matches) subjects", count: matches, selection: .all)
            ForEach([10, 25].filter { $0 < matches }, id: \.self) { amount in
                option("\(amount) subjects", count: amount, selection: .preset(amount))
            }
            if matches > 1 {
                LabeledContent("Custom") {
                    TextField("Custom subject count", text: $customCount, prompt:
                        Text("1–\(matches)").foregroundColor(AppTheme.secondaryText(for: colorScheme))
                    )
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .focused($editingCustom)
                        .accessibilityLabel("Custom subject count")
                        .accessibilityIdentifier("review-size-custom")
                        .onChange(of: editingCustom) { _, focused in
                            if focused { choice = .custom }
                        }
                }
                // At larger text sizes the label and field stack within a single focus frame.
                .contentShape(Rectangle())
                .onTapGesture { editingCustom = true }
            }
        } header: {
            Text("This session")
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        } footer: {
            Group {
                if count == setup.available {
                    Text("Review every due subject. Meaning and reading count together.")
                } else if let count {
                    Text("\(count) of \(setup.available) subjects. Meaning and reading count together. The rest stay due.")
                } else if matches == 1 {
                    Text("Select the one matching subject or change your filters.")
                } else {
                    Text("Enter a whole number from 1 to \(matches).")
                }
            }
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        }
    }

    private func option(_ title: String, count: Int, selection: Choice) -> some View {
        let selected = choice == selection || (count == 1 && choice == .custom && Int(customCount) == 1)
        return Button {
            editingCustom = false
            customCount = ""
            choice = selection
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
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("review-size-\(count)")
    }
}
