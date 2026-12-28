import Accessibility
import SwiftUI
import WaniKaniCore

@MainActor
struct ReviewSessionSizeSheet: View {
    @State private var setup: ReviewSessionSetup
    @ObservedObject var viewModel: ReviewSessionViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var showingFilters = false
    @State private var customCount: String
    @FocusState private var editingCustom: Bool
    @State private var saveFailed = false

    init(setup: ReviewSessionSetup, viewModel: ReviewSessionViewModel) {
        _setup = State(initialValue: setup)
        self.viewModel = viewModel
        let initial = viewModel.sessionSize?.selected ?? setup.available
        _customCount = State(initialValue: setup.choice == .custom ? String(initial) : "")
    }

    var body: some View {
        let (matches, suggested, count) = setup.counts(customCount: customCount)
        NavigationStack {
            Form {
                ReviewSessionFiltersSection(
                    levels: setup.levels, matchingCount: matches, filter: $setup.filter, isExpanded: $showingFilters
                )
                if matches > 0 {
                    sizeOptions(matches: matches, suggested: suggested, count: count)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: editingCustom ? 20 : 0) {
                if editingCustom && matches > 1 {
                    countAccessory(matches: matches, count: count)
                }
            }
            .onChange(of: showingFilters) { _, _ in editingCustom = false }
            .onChange(of: setup.filter) { _, _ in editingCustom = false }
            .onChange(of: matches) { _, current in
                if case .preset(let amount) = setup.choice, amount >= current {
                    customCount = String(amount)
                    setup.choice = .custom
                }
            }
            .navigationTitle("Session size")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .tint(Color.primary)
                        .accessibilityIdentifier("review-size-cancel")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", systemImage: "checkmark") {
                        guard let count else { return }
                        Task { [setup] in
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

    private func sizeOptions(matches: Int, suggested: Int, count: Int?) -> some View {
        let amount = suggested == 1 ? "1 subject" : "\(suggested) subjects"
        let estimate = "\(amount). We estimate \(setup.pace.secondsPerQuestion) seconds per question "
            + "and leave a minute for retries. No timer or cutoff."
        return Section {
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
                            if focused { setup.choice = .custom }
                        }
                }
                // At larger text sizes the label and field stack within a single focus frame.
                .contentShape(Rectangle())
                .onTapGesture { editingCustom = true }
            }
            // Keep the estimate out of the number pad’s way. Dismissing it restores the choice.
            if !editingCustom {
                option("I have five minutes", count: suggested, selection: .fiveMinutes, detail: estimate)
                    .accessibilityLabel("I have five minutes")
                    .accessibilityValue(estimate)
            }
            if setup.choice == .fiveMinutes {
                Picker("Time per question", selection: $setup.pace) {
                    ForEach(ReviewSessionPace.allCases, id: \.self) { pace in
                        Text("\(pace.secondsPerQuestion) seconds").tag(pace)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityLabel("Estimated time per question")
                .accessibilityIdentifier("review-size-pace")
                .onChange(of: estimate) { _, _ in
                    AccessibilityNotification.Announcement(
                        "\(amount) at \(setup.pace.secondsPerQuestion) seconds per question."
                    ).post()
                }
            }
        } header: {
            Text("This session")
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        } footer: {
            if !editingCustom {
                footer(matches: matches, count: count)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
        }
    }

    private func countAccessory(matches: Int, count: Int?) -> some View {
        HStack(spacing: 12) {
            if let count {
                Text(count == 1 ? "1 subject selected" : "\(count) subjects selected")
            } else {
                Text("Enter a whole number from 1 to \(matches).")
            }
            Spacer(minLength: 0)
            Button {
                editingCustom = false
            } label: {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.body)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide Keyboard")
            .accessibilityIdentifier("review-size-hide-keyboard")
        }
        .font(.subheadline)
        .foregroundStyle(Color.primary)
        .padding(.leading, 20)
        .padding(.trailing, 10)
        .padding(.vertical, 4)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .overlay(alignment: .top) { Divider() }
    }

    @ViewBuilder
    private func footer(matches: Int, count: Int?) -> some View {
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

    private func option(
        _ title: String, count: Int, selection: ReviewSessionSetup.Choice, detail: String? = nil
    ) -> some View {
        let selected = setup.choice == selection ||
            (selection == .all && count == 1 && setup.choice == .custom && Int(customCount) == 1)
        return Button {
            editingCustom = false
            customCount = ""
            setup.choice = selection
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(title).foregroundStyle(Color.primary)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                }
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
        .accessibilityIdentifier(selection == .fiveMinutes ? "review-size-five-minutes" : "review-size-\(count)")
    }
}
