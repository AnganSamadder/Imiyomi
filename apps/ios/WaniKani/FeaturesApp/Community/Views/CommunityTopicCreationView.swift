import Accessibility
import SwiftUI
import WaniKaniCore

struct CommunityTopicCreationEntryView: View {
    @ObservedObject var viewModel: CommunityTopicCreationViewModel
    let selectedCategory: CommunityCategory?
    let categories: [CommunityCategory]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppCard {
            Label("Start a Discussion", systemImage: "square.and.pencil")
                .font(.headline)
                .foregroundStyle(AppTheme.primaryText(for: colorScheme))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .fixedSize(horizontal: false, vertical: true)
            Button("New Topic") {
                Task {
                    await viewModel.present(
                        selectedCategoryID: selectedCategory?.id,
                        availableCategories: categories
                    )
                }
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
            .disabled(viewModel.capability != .available)
            .accessibilityHint(accessibilityHint)
            .accessibilityIdentifier("community-new-topic")
        }
        .accessibilityElement(children: .contain)
        .sheet(
            isPresented: Binding(
                get: { viewModel.isPresented },
                set: { isPresented in
                    if !isPresented { Task { await viewModel.dismiss() } }
                }
            )
        ) {
            CommunityTopicComposerView(viewModel: viewModel)
        }
    }

    private var message: String {
        switch viewModel.capability {
        case .signedOut:
            return "Native topic creation is signed out. Public browsing remains available, and no Community writer exists in this production session."
        case .permissionDenied:
            return "This Community session does not have permission to create topics."
        case .unavailable:
            return "Topic creation is unavailable in this read-only session."
        case .available:
            break
        }

        switch viewModel.state {
        case .failed(let message):
            return message
        case .corruptLedger:
            return "The local topic ledger could not be validated. Creation is blocked to prevent a duplicate request."
        default:
            return selectedCategory.map { "Create a local fixture topic in \($0.name)." }
                ?? "Create a local fixture topic with a title, body, and optional category."
        }
    }

    private var accessibilityHint: String {
        switch viewModel.capability {
        case .available:
            "Opens the native local-only topic composer"
        case .signedOut:
            "Explains that native topic creation is signed out"
        case .permissionDenied:
            "Explains that this session cannot create topics"
        case .unavailable:
            "Explains that topic creation is unavailable"
        }
    }
}

private struct CommunityTopicComposerView: View {
    @ObservedObject var viewModel: CommunityTopicCreationViewModel
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var focusedField: Field?
    @State private var isBodyFocused = false
    @State private var showsDiscardConfirmation = false

    private enum Field: Hashable {
        case title
    }

    private var titleBinding: Binding<String> {
        Binding(get: { viewModel.draft.title }, set: viewModel.updateTitle)
    }

    private var bodyBinding: Binding<String> {
        Binding(get: { viewModel.draft.rawBody }, set: viewModel.updateBody)
    }

    private var categoryBinding: Binding<Int?> {
        Binding(get: { viewModel.draft.categoryID }, set: viewModel.updateCategory)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    titleField
                    bodyField
                    categoryPicker
                    creationStatus
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("New Topic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { composerToolbar }
            .safeAreaInset(edge: .bottom) { discardControl }
            .confirmationDialog(
                "Discard this topic draft?",
                isPresented: $showsDiscardConfirmation
            ) {
                Button("Discard Draft", role: .destructive) {
                    Task { await viewModel.discardDraft() }
                }
                Button("Keep Draft", role: .cancel) {}
            } message: {
                Text("This removes the locally saved title, body, category, and any safely retryable request. An uncertain request must be reconciled instead.")
            }
            .interactiveDismissDisabled(viewModel.state.isPending)
            .defaultFocus($focusedField, .title)
            .onChange(of: focusedField) { _, field in
                if field == .title { isBodyFocused = false }
            }
            .onChange(of: isBodyFocused) { _, focused in
                if focused { focusedField = nil }
            }
            .onDisappear { Task { await viewModel.persistDraft() } }
        }
    }

    private var titleField: some View {
        TextField("Title", text: titleBinding, axis: .vertical)
            .font(.body)
            .lineLimit(1...3)
            .textInputAutocapitalization(.sentences)
            .submitLabel(.next)
            .focused($focusedField, equals: .title)
            .onSubmit {
                focusedField = nil
                isBodyFocused = true
            }
            .padding(12)
            .frame(minHeight: 44)
            .background(AppTheme.cardBackground(for: colorScheme))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
            }
            .compositingGroup()
            .clipShape(.rect(cornerRadius: 12))
            .disabled(viewModel.isDraftLocked)
            .accessibilityHint("Enter the discussion title")
            .accessibilityIdentifier("community-topic-title")
    }

    private var bodyField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Body")
                .font(.headline)
            CommunityRawBodyEditor(
                text: bodyBinding,
                isFocused: $isBodyFocused,
                isEditable: !viewModel.isDraftLocked && viewModel.state != .corruptLedger,
                documentID: "new-topic-body",
                minimumHeight: 220,
                editorLabel: "Topic body",
                editorHint: "Enter a multiline discussion body",
                editorIdentifier: "community-topic-body",
                insertionIdentifier: "community-topic-insert-spoiler"
            )
                .padding(8)
                .background(AppTheme.cardBackground(for: colorScheme))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(AppTheme.cardBorder(for: colorScheme), lineWidth: 1)
                }
                .compositingGroup()
                .clipShape(.rect(cornerRadius: 12))
        }
    }

    private var categoryPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Category")
                .font(.headline)
            Picker("Category", selection: categoryBinding) {
                Text("No category").tag(nil as Int?)
                ForEach(viewModel.categories, id: \.id) { category in
                    Text(category.name).tag(category.id as Int?)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .disabled(viewModel.isDraftLocked)
            .accessibilityHint("Choose an optional Community category")
            .accessibilityIdentifier("community-topic-category")
        }
    }

    @ToolbarContentBuilder
    private var composerToolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(viewModel.dismissActionTitle) { Task { await viewModel.dismiss() } }
                .disabled(viewModel.state.isPending)
                .accessibilityIdentifier("community-topic-cancel")
        }
        ToolbarItem(placement: .confirmationAction) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Button("Create") { Task { await viewModel.submit() } }
                    .disabled(!viewModel.canSubmit(at: context.date))
                    .accessibilityHint("Creates this topic only in the isolated local fixture")
                    .accessibilityIdentifier("community-topic-create")
            }
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") {
                focusedField = nil
                isBodyFocused = false
            }
                .accessibilityIdentifier("community-topic-keyboard-done")
        }
    }

    @ViewBuilder
    private var discardControl: some View {
        if viewModel.draft.hasUserContent,
           viewModel.canDiscardDraft,
           viewModel.state.createdTopic == nil {
            Button("Discard Draft", role: .destructive) {
                showsDiscardConfirmation = true
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 44)
            .padding(.horizontal)
            .accessibilityIdentifier("community-topic-discard")
        }
    }

    @ViewBuilder
    private var creationStatus: some View {
        Group {
            switch viewModel.state {
            case .idle:
                if let validation = viewModel.validationMessage,
                   viewModel.draft.hasUserContent {
                    failure(validation)
                } else {
                    Text("This draft is saved only in the isolated app fixture until local success or explicit discard.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            case .pending:
                Label("Creating local topic…", systemImage: "hourglass")
                    .accessibilityIdentifier("community-topic-pending")
            case .succeeded(_, let topic):
                success(topic)
            case .signedOut:
                failure("Native topic creation is signed out. No request can be sent from this production session.")
            case .permissionDenied:
                failure("This Community session does not have permission to create topics.")
            case .offline:
                retry("The request was proven not to have left this device. Retry uses the exact frozen topic.")
            case .serverError(_, let statusCode):
                reconcile(
                    "Community returned server error \(statusCode). Reconcile the frozen topic before any retry."
                )
            case .rateLimited(_, let retryAt):
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    retry(
                        "Wait \(viewModel.retrySecondsRemaining(at: context.date)) seconds before retrying the exact topic (deadline \(retryAt.formatted(date: .omitted, time: .standard))).",
                        at: context.date
                    )
                }
            case .retryable(_, let message):
                retry(message)
            case .ambiguous:
                reconcile("Community may have accepted this topic. Reconcile before trying again.")
            case .reconciliationOffline:
                reconcile("Reconciliation is offline. The frozen topic remains protected; try reconciliation again when connected.")
            case .reconciliationServerError(_, let statusCode):
                reconcile("Reconciliation received server error \(statusCode). The frozen topic remains protected.")
            case .reconciliationRateLimited(_, let retryAt):
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    reconcile(
                        "Reconciliation is rate limited. Try again after \(retryAt.formatted(date: .omitted, time: .standard)).",
                        at: context.date
                    )
                }
            case .reconciliationRetryable(_, let message):
                reconcile(message)
            case .corruptLedger:
                failure("The local creation ledger is corrupt or mismatched. Creation is blocked to prevent a duplicate request.")
            case .failed(let message):
                failure(message)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.updatesFrequently)
        .onChange(of: viewModel.state, initial: true) { _, state in
            let message = accessibilityMessage(for: state)
            if !message.isEmpty {
                AccessibilityNotification.Announcement(message).post()
            }
        }
    }

    private func success(_ topic: CommunityTopic) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Local topic created.", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .accessibilityIdentifier("community-topic-success")
            NavigationLink {
                CommunityCreatedTopicConfirmationView(topic: topic)
            } label: {
                Label("View Created Topic", systemImage: "arrow.right.circle.fill")
            }
            .buttonStyle(.borderedProminent)
            .frame(minHeight: 44)
            .accessibilityIdentifier("community-topic-view-created")
        }
    }

    private func reconcile(_ message: String, at date: Date? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            failure(message)
            Button("Reconcile Result") { Task { await viewModel.reconcile() } }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                .disabled(!viewModel.canReconcile(at: date))
                .accessibilityIdentifier("community-topic-reconcile")
        }
    }

    private func retry(_ message: String, at date: Date? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            failure(message)
            Button("Retry Same Topic") { Task { await viewModel.submit() } }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                .disabled(!viewModel.canSubmit(at: date))
                .accessibilityIdentifier("community-topic-retry")
        }
    }

    private func failure(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.caption)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("community-topic-failure")
    }

    private func accessibilityMessage(
        for state: CommunityTopicCreationViewModel.State
    ) -> String {
        switch state {
        case .idle:
            viewModel.validationMessage ?? ""
        case .pending:
            "Creating local topic."
        case .succeeded:
            "Local topic created."
        case .signedOut:
            "Native topic creation is signed out."
        case .permissionDenied:
            "This session cannot create topics."
        case .offline:
            "The topic was not sent. The exact topic is safe to retry."
        case .serverError(let attempt, let statusCode):
            "Server error \(statusCode) left \(attempt.title) uncertain."
        case .rateLimited:
            "Topic creation was rate limited. The exact topic remains frozen."
        case .retryable(_, let message), .failed(let message):
            message
        case .ambiguous:
            "The topic result is uncertain. Reconcile before retrying."
        case .reconciliationOffline:
            "Reconciliation is offline. The frozen topic remains protected."
        case .reconciliationServerError(_, let statusCode):
            "Reconciliation received server error \(statusCode). The frozen topic remains protected."
        case .reconciliationRateLimited:
            "Reconciliation is rate limited. The frozen topic remains protected."
        case .reconciliationRetryable(_, let message):
            message
        case .corruptLedger:
            "The local topic ledger is invalid. Topic creation is blocked."
        }
    }
}

private struct CommunityCreatedTopicConfirmationView: View {
    let topic: CommunityTopic

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label("Created in Local Fixture", systemImage: "checkmark.shield.fill")
                    .font(.headline)
                Text(topic.title)
                    .font(.title2.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Topic ID \(topic.id) · \(topic.postsCount) post")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("No live Community request was sent. This destination exists only to verify the native completion flow safely.")
                    .font(.body)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle("Created Topic")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("community-created-topic")
    }
}
