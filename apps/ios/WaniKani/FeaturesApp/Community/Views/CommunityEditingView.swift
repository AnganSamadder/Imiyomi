import Accessibility
import SwiftUI
import WaniKaniCore

struct CommunityEditingView: View {
    @AppAppearance private var appearance
    private enum Field: Hashable {
        case title
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var viewModel: CommunityEditingViewModel
    @FocusState private var focusedField: Field?
    @State private var isBodyFocused = false
    @State private var confirmsDiscard = false

    init(viewModel: CommunityEditingViewModel) {
        self.viewModel = viewModel
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let draft = viewModel.draft {
                        originalContent(draft)
                        draftFields(draft)
                        validationContent
                        stateContent
                    } else {
                        stateContent
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(appearance.screenBackground)
            .navigationTitle(editorTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(viewModel.dismissActionTitle) {
                        Task {
                            await viewModel.dismiss()
                            dismiss()
                        }
                    }
                    .disabled(viewModel.state.isPending)
                    .accessibilityIdentifier("community-edit-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await viewModel.submit() } }
                        .disabled(!viewModel.canSubmit())
                        .accessibilityIdentifier("community-edit-save")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        focusedField = nil
                        isBodyFocused = false
                    }
                        .accessibilityIdentifier("community-edit-keyboard-done")
                }
            }
            .safeAreaInset(edge: .bottom) {
                if viewModel.canDiscardDraft {
                    Button("Discard Draft", role: .destructive) { confirmsDiscard = true }
                        .buttonStyle(.bordered)
                        .foregroundStyle(
                            colorScheme == .dark
                                ? Color(red: 1, green: 0.65, blue: 0.63)
                                : AppTheme.errorText(for: colorScheme)
                        )
                        .frame(minHeight: 44)
                        .padding(.horizontal)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(appearance.screenBackground)
                        .accessibilityIdentifier("community-edit-discard")
                }
            }
            .confirmationDialog(
                "Discard this edit?",
                isPresented: $confirmsDiscard
            ) {
                Button("Discard Draft", role: .destructive) {
                    Task {
                        await viewModel.discardDraft()
                        dismiss()
                    }
                }
                Button("Keep Editing", role: .cancel) {}
            } message: {
                Text("The original Community content is unchanged. Only this local draft will be removed.")
            }
        }
        .interactiveDismissDisabled(viewModel.state.isPending)
        .onChange(of: focusedField) { _, field in
            if field == .title { isBodyFocused = false }
        }
        .onChange(of: isBodyFocused) { _, focused in
            if focused { focusedField = nil }
        }
    }

    private var editorTitle: String {
        guard let draft = viewModel.draft else { return "Edit Community" }
        switch draft.subject.target {
        case .post:
            return "Edit Post"
        case .topic:
            return "Edit Topic"
        }
    }

    @ViewBuilder
    private func originalContent(_ draft: CommunityEditingDraft) -> some View {
        AppSectionTitle(icon: "doc.text.magnifyingglass", text: "Original")
        AppCard {
            switch draft.subject.original {
            case .postBody(let raw):
                Text(raw)
                    .font(.body)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("community-edit-original-body")
            case .topicMetadata(let title, let categoryID):
                Text(title)
                    .font(.headline)
                    .accessibilityIdentifier("community-edit-original-title")
                Text(categoryName(for: categoryID))
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .accessibilityLabel("Original category, \(categoryName(for: categoryID))")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Original Community content")
    }

    @ViewBuilder
    private func draftFields(_ draft: CommunityEditingDraft) -> some View {
        AppSectionTitle(icon: "square.and.pencil", text: "Draft")
        AppCard {
            switch draft.edited {
            case .postBody(let raw):
                Text("Post body")
                    .font(.headline)
                CommunityRawBodyEditor(
                    text: Binding(
                        get: { currentPostBody ?? raw },
                        set: viewModel.updatePostBody
                    ),
                    isFocused: $isBodyFocused,
                    isEditable: !viewModel.isDraftLocked && viewModel.state != .corruptLedger,
                    documentID: draft.subject.target.storageKey,
                    minimumHeight: 180,
                    editorLabel: "Post body draft",
                    editorHint: "Edit the exact raw body saved by the fixture",
                    editorIdentifier: "community-edit-post-body",
                    insertionIdentifier: "community-edit-insert-spoiler"
                )
                .padding(8)
                .background(appearance.screenBackground)
                .clipShape(.rect(cornerRadius: 8))
            case .topicMetadata(let title, let categoryID):
                TextField(
                    "Topic title",
                    text: Binding(
                        get: { currentTopicTitle ?? title },
                        set: viewModel.updateTopicTitle
                    )
                )
                .focused($focusedField, equals: .title)
                .textInputAutocapitalization(.sentences)
                .autocorrectionDisabled(false)
                .disabled(viewModel.isDraftLocked)
                .accessibilityIdentifier("community-edit-topic-title")

                Picker(
                    "Category",
                    selection: Binding<Int?>(
                        get: {
                            guard case .topicMetadata(_, let currentCategoryID) = viewModel.draft?.edited else {
                                return categoryID
                            }
                            return currentCategoryID
                        },
                        set: viewModel.updateTopicCategory
                    )
                ) {
                    Text("Uncategorized").tag(Int?.none)
                    ForEach(viewModel.categories, id: \.id) { category in
                        Text(category.name).tag(Optional(category.id))
                    }
                }
                .pickerStyle(.menu)
                .disabled(viewModel.isDraftLocked)
                .accessibilityIdentifier("community-edit-topic-category")
            }
        }
    }

    @ViewBuilder
    private var validationContent: some View {
        if let message = viewModel.validationMessage, !viewModel.isDraftLocked {
            Label(message, systemImage: "exclamationmark.circle")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityIdentifier("community-edit-validation")
        }
    }

    @ViewBuilder
    private var stateContent: some View {
        if viewModel.state != .idle {
            AppCard {
                Label(stateMessage, systemImage: stateIcon)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                    .accessibilityAddTraits(.updatesFrequently)
                    .accessibilityIdentifier("community-edit-state")
                recoveryControls
            }
            .onChange(of: viewModel.state, initial: true) { _, state in
                if state != .idle {
                    AccessibilityNotification.Announcement(stateMessage).post()
                }
            }
        }
    }

    @ViewBuilder
    private var recoveryControls: some View {
        switch viewModel.state {
        case .offline, .retryable:
            retryButton(date: nil)
        case .rateLimited:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(alignment: .leading, spacing: 8) {
                    Text("Retry available in \(viewModel.retrySecondsRemaining(at: context.date)) seconds.")
                        .font(.caption)
                    retryButton(date: context.date)
                }
            }
        case .serverError, .ambiguous, .reconciliationOffline,
             .reconciliationServerError, .reconciliationRetryable:
            reconcileButton(date: nil)
        case .reconciliationRateLimited:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(alignment: .leading, spacing: 8) {
                    Text("Reconciliation available in \(viewModel.retrySecondsRemaining(at: context.date)) seconds.")
                        .font(.caption)
                    reconcileButton(date: context.date)
                }
            }
        default:
            EmptyView()
        }
    }

    private func retryButton(date: Date?) -> some View {
        Button("Retry Same Frozen Edit") { Task { await viewModel.submit() } }
            .buttonStyle(.borderedProminent)
            .tint(appearance.accent)
            .foregroundStyle(appearance.accent.legibleForeground)
            .frame(minHeight: 44)
            .disabled(!viewModel.canSubmit(at: date))
            .accessibilityIdentifier("community-edit-retry")
    }

    private func reconcileButton(date: Date?) -> some View {
        Button("Reconcile Edit Result") { Task { await viewModel.reconcile() } }
            .buttonStyle(.borderedProminent)
            .tint(appearance.accent)
            .foregroundStyle(appearance.accent.legibleForeground)
            .frame(minHeight: 44)
            .disabled(!viewModel.canReconcile(at: date))
            .accessibilityIdentifier("community-edit-reconcile")
    }

    private var stateMessage: String {
        switch viewModel.state {
        case .idle: ""
        case .pending: "Saving this frozen edit locally…"
        case .succeeded: "The fixture accepted this edit. No live Community content changed."
        case .signedOut: "Sign in to Community before editing."
        case .permissionDenied: "Your Community account does not have permission to edit this content."
        case .offline: "The edit was not sent. Retry uses the exact frozen change."
        case .serverError(_, let statusCode):
            "Community returned server error \(statusCode). Reconcile before retrying."
        case .rateLimited(_, let retryAt):
            "Community asked this app to wait until \(retryAt.formatted(date: .omitted, time: .standard))."
        case .retryable(_, let message), .reconciliationRetryable(_, let message): message
        case .ambiguous: "Community may have accepted this edit. Reconcile before retrying."
        case .reconciliationOffline: "Reconciliation is offline. The exact edit remains frozen."
        case .reconciliationServerError(_, let statusCode):
            "Reconciliation returned server error \(statusCode). The exact edit remains frozen."
        case .reconciliationRateLimited(_, let retryAt):
            "Reconciliation is rate limited until \(retryAt.formatted(date: .omitted, time: .standard))."
        case .targetConflict(let frozen, let requested):
            "A frozen edit for \(targetDescription(frozen.target)) must be resolved before editing \(targetDescription(requested)). No new edit was sent."
        case .corruptLedger: "The local editing ledger could not be validated. No edit was sent."
        case .failed(let message): message
        }
    }

    private var stateIcon: String {
        switch viewModel.state {
        case .idle: "circle"
        case .pending: "hourglass"
        case .succeeded: "checkmark.circle.fill"
        case .signedOut: "person.crop.circle.badge.xmark"
        case .permissionDenied: "hand.raised.fill"
        case .offline, .reconciliationOffline: "wifi.slash"
        case .rateLimited, .reconciliationRateLimited: "clock.badge.exclamationmark"
        case .ambiguous: "questionmark.circle.fill"
        case .targetConflict: "arrow.triangle.branch"
        case .serverError, .retryable, .reconciliationServerError,
             .reconciliationRetryable, .corruptLedger, .failed:
            "exclamationmark.triangle.fill"
        }
    }

    private var currentPostBody: String? {
        guard case .postBody(let raw) = viewModel.draft?.edited else { return nil }
        return raw
    }

    private var currentTopicTitle: String? {
        guard case .topicMetadata(let title, _) = viewModel.draft?.edited else { return nil }
        return title
    }

    private func categoryName(for categoryID: Int?) -> String {
        guard let categoryID else { return "Uncategorized" }
        return viewModel.categories.first(where: { $0.id == categoryID })?.name
            ?? "Category \(categoryID)"
    }

    private func targetDescription(_ target: CommunityEditingTarget) -> String {
        switch target {
        case .post(let id): "post \(id)"
        case .topic(let id): "topic \(id)"
        }
    }
}
