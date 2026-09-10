import Accessibility
import SwiftUI
import UIKit

struct CommunityExternalLinkConfirmationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let confirmation: CommunityExternalLinkConfirmation
    @Binding var feedback: CommunityLinkFeedback?
    let systemActionPolicy: CommunitySystemActionPolicy
    @State private var result: CommunityLinkActionOutcome?

    init(
        confirmation: CommunityExternalLinkConfirmation,
        feedback: Binding<CommunityLinkFeedback?>,
        systemActionPolicy: CommunitySystemActionPolicy = .currentProcess
    ) {
        self.confirmation = confirmation
        _feedback = feedback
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
                    if let result {
                        Label(result.message, systemImage: result.symbolName)
                            .font(.footnote)
                            .foregroundStyle(result.isFailure ? Color.red : Color.secondary)
                            .accessibilityAddTraits(.updatesFrequently)
                            .accessibilityLabel(result.message)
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
                        .disabled(result != nil)
                        .accessibilityHint("Opens \(confirmation.host) outside the app")
                        .accessibilityIdentifier("community-external-link-continue")
                    Button(result == nil ? "Cancel" : "Done", role: .cancel, action: cancelOrDismiss)
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("community-external-link-cancel")
                }
                .padding()
                .background(.bar)
            }
        }
    }

    private func continueInBrowser() {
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
        openURL(confirmation.url) { accepted in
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

    private func record(_ outcome: CommunityLinkActionOutcome) {
        result = outcome
        feedback = CommunityLinkFeedback(
            sourceID: confirmation.feedbackID,
            outcome: outcome
        )
        AccessibilityNotification.Announcement(outcome.message).post()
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
