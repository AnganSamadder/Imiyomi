import Accessibility
import SwiftUI
import UIKit

struct CommunityExternalLinkConfirmationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let confirmation: CommunityExternalLinkConfirmation
    let linkActions: CommunityLinkActionAdapter
    let onResult: (CommunityLinkActionOutcome, Bool) -> Void
    let systemActionPolicy: CommunitySystemActionPolicy
    @State private var result: CommunityLinkActionOutcome?
    @State private var resultIsSimulated = false
    @State private var isOpening = false

    init(
        confirmation: CommunityExternalLinkConfirmation,
        linkActions: CommunityLinkActionAdapter,
        onResult: @escaping (CommunityLinkActionOutcome, Bool) -> Void,
        systemActionPolicy: CommunitySystemActionPolicy = .currentProcess
    ) {
        self.confirmation = confirmation
        self.linkActions = linkActions
        self.onResult = onResult
        self.systemActionPolicy = systemActionPolicy
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label("External website", systemImage: "safari.fill")
                        .font(.headline)
                    Text(confirmation.label)
                        .font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(confirmation.host)
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("Destination domain, \(confirmation.host)")
                    Text("The app will not include your WaniKani API token or Community session in this handoff.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if linkActions.simulatesInteractionOutcomes {
                        Text("Local fixture: Continue simulates a rejected open request. No browser will open.")
                            .font(.subheadline)
                            .accessibilityIdentifier("community-external-link-simulation")
                    }
                    if let result {
                        Label(resultMessage(result), systemImage: result.symbolName)
                            .font(.footnote)
                            .foregroundStyle(result.isFailure ? Color.red : Color.secondary)
                            .accessibilityAddTraits(.updatesFrequently)
                            .accessibilityLabel(resultMessage(result))
                            .accessibilityIdentifier("community-external-link-result")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Open External Link?")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button("Continue in Browser", action: continueInBrowser)
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .disabled(result != nil || isOpening)
                        .accessibilityHint(linkActions.isIsolated
                            ? "Handles this request locally without opening a browser"
                            : "Opens \(confirmation.host) outside the app")
                        .accessibilityIdentifier("community-external-link-continue")
                    Button(result == nil ? "Cancel" : "Done", role: .cancel, action: cancelOrDismiss)
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .disabled(isOpening)
                    .accessibilityIdentifier("community-external-link-cancel")
                }
                .padding()
                .background(.bar)
            }
        }
        .interactiveDismissDisabled(isOpening)
    }

    private func continueInBrowser() {
        guard result == nil, !isOpening else { return }
        switch linkActions.externalDisposition(for: confirmation) {
        case .blocked(let outcome):
            record(outcome)
            return
        case .simulated(let outcome):
            record(outcome, isSimulated: true)
            return
        case .system:
            break
        }
        switch CommunityExternalHandoffPreflight.decision(
            for: confirmation,
            systemActionPolicy: systemActionPolicy
        ) {
        case .blocked(let outcome):
            record(outcome)
            return
        case .allowed:
            break
        }
        isOpening = true
        openURL(confirmation.url) { accepted in
            isOpening = false
            record(
                accepted
                    ? .externalAccepted(host: confirmation.host)
                    : .externalDeclined(host: confirmation.host)
            )
        }
    }

    private func cancelOrDismiss() {
        if result == nil {
            record(.externalCancelled(host: confirmation.host))
        }
        dismiss()
    }

    private func resultMessage(_ outcome: CommunityLinkActionOutcome) -> String {
        CommunityLinkFeedback(
            sourceID: confirmation.feedbackID, outcome: outcome, isSimulated: resultIsSimulated
        ).message
    }

    private func record(_ outcome: CommunityLinkActionOutcome, isSimulated: Bool = false) {
        guard result == nil else { return }
        result = outcome
        resultIsSimulated = isSimulated
        onResult(outcome, isSimulated)
    }
}

/// An inert native presentation for manual fixture outcomes. It contains no
/// activity-controller factory, external URL action, or destination picker.
struct CommunityFixtureShareSheet: View {
    let request: CommunityShareRequest
    let onResult: (CommunityLinkActionOutcome) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Local share simulation")
                        .font(.headline)
                    Text("No system share sheet or external destination is used. Choose a simulated result or cancel.")
                    Text(request.url.absoluteString)
                        .font(.callout.monospaced())
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Simulate Sharing Failure") {
                        complete(.shareFailed(kind: request.kind))
                    }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("community-fixture-share-failure")
                    Button("Simulate Sharing Completion") {
                        complete(.shareCompleted(kind: request.kind))
                    }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("community-fixture-share-completion")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Share \(request.kind.title)")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button("Cancel", role: .cancel) {
                    complete(.shareCancelled(kind: request.kind))
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding()
                .background(.bar)
                .accessibilityIdentifier("community-fixture-share-cancel")
            }
        }
        .accessibilityIdentifier("community-fixture-share-sheet")
    }

    private func complete(_ outcome: CommunityLinkActionOutcome) {
        onResult(CommunityCanonicalLinkPolicy.isValidCanonicalURL(request.url, kind: request.kind)
            ? outcome : .shareFailed(kind: request.kind))
    }
}

@MainActor
protocol CommunityActivityControllerFactory {
    func makeController(
        request: CommunityShareRequest,
        onResult: @escaping @MainActor (CommunityLinkActionOutcome) -> Void
    ) -> UIActivityViewController
}

@MainActor
struct SystemCommunityActivityControllerFactory: CommunityActivityControllerFactory {
    func makeController(
        request: CommunityShareRequest,
        onResult: @escaping @MainActor (CommunityLinkActionOutcome) -> Void
    ) -> UIActivityViewController {
        let controller = UIActivityViewController(
            activityItems: [
                "WaniKani Community: \(request.title)",
                request.url
            ],
            applicationActivities: nil
        )
        controller.completionWithItemsHandler = { _, completed, _, error in
            let outcome = CommunityLinkActionOutcome.shareResult(
                kind: request.kind,
                completed: completed,
                hasError: error != nil
            )
            Task { @MainActor in
                onResult(outcome)
            }
        }
        return controller
    }
}

enum CommunityActivityControllerConstruction {
    case activity(UIActivityViewController)
    case blocked(CommunityLinkActionOutcome)
}

@MainActor
enum CommunityActivityControllerBoundary {
    static func construct(
        request: CommunityShareRequest,
        systemActionPolicy: CommunitySystemActionPolicy,
        factory: any CommunityActivityControllerFactory,
        onResult: @escaping @MainActor (CommunityLinkActionOutcome) -> Void
    ) -> CommunityActivityControllerConstruction {
        guard systemActionPolicy == .allowed else {
            return .blocked(.shareFixtureBlocked(kind: request.kind))
        }
        guard CommunityCanonicalLinkPolicy.isValidCanonicalURL(
            request.url,
            kind: request.kind
        ) else {
            return .blocked(.shareFailed(kind: request.kind))
        }
        return .activity(factory.makeController(request: request, onResult: onResult))
    }
}

@MainActor
struct CommunityActivityShareSheet: UIViewControllerRepresentable {
    let request: CommunityShareRequest
    let systemActionPolicy: CommunitySystemActionPolicy
    let controllerFactory: any CommunityActivityControllerFactory
    let onResult: @MainActor (CommunityLinkActionOutcome) -> Void

    init(
        request: CommunityShareRequest,
        systemActionPolicy: CommunitySystemActionPolicy = .currentProcess,
        controllerFactory: (any CommunityActivityControllerFactory)? = nil,
        onResult: @escaping @MainActor (CommunityLinkActionOutcome) -> Void
    ) {
        self.request = request
        self.systemActionPolicy = systemActionPolicy
        self.controllerFactory = controllerFactory ?? SystemCommunityActivityControllerFactory()
        self.onResult = onResult
    }

    func makeUIViewController(context _: Context) -> UIViewController {
        switch CommunityActivityControllerBoundary.construct(
            request: request,
            systemActionPolicy: systemActionPolicy,
            factory: controllerFactory,
            onResult: onResult
        ) {
        case .activity(let controller):
            return controller
        case .blocked(let outcome):
            Task { @MainActor in
                onResult(outcome)
            }
            return UIViewController()
        }
    }

    func updateUIViewController(
        _: UIViewController,
        context _: Context
    ) {}
}
