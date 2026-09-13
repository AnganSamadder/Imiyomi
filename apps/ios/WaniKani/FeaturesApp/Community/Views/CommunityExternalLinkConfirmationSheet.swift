import Accessibility
import SwiftUI
import UIKit

struct CommunityExternalLinkConfirmationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    let confirmation: CommunityExternalLinkConfirmation
    let linkActions: CommunityLinkActionAdapter
    let onResult: (CommunityLinkActionOutcome, Bool) -> Void
    let systemActionPolicy: CommunitySystemActionPolicy
    @State private var result: CommunityLinkActionOutcome?
    @State private var resultIsSimulated = false
    @State private var isOpening = false
    private let resultAnchor = "community-external-link-result-anchor"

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
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Label("External website", systemImage: "safari.fill")
                            .font(.headline)
                        Text(confirmation.label)
                            .font(.body.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        CommunityDestinationHostname(host: confirmation.host)
                        Text("The app will not include your WaniKani API token or Community session in this handoff.")
                            .font(.subheadline)
                            .foregroundStyle(Color.primary)
                        if linkActions.simulatesInteractionOutcomes {
                            Text("Local fixture: Continue simulates a rejected open request. No browser will open.")
                                .font(.subheadline)
                                .accessibilityIdentifier("community-external-link-simulation")
                        }
                        if let result {
                            Label(resultMessage(result), systemImage: result.symbolName)
                                .font(.footnote)
                                .foregroundStyle(result.isFailure ? AppTheme.errorText(for: colorScheme) : Color.secondary)
                                .accessibilityAddTraits(.updatesFrequently)
                                .accessibilityLabel(resultMessage(result))
                                .accessibilityIdentifier("community-external-link-result")
                                .id(resultAnchor)
                                .task(id: dynamicTypeSize) {
                                    // Wait for the inserted result and any text-size reflow.
                                    await Task.yield()
                                    guard !Task.isCancelled else { return }
                                    proxy.scrollTo(resultAnchor, anchor: .bottom)
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                }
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
                    Button(role: .cancel, action: cancelOrDismiss) {
                        Text(result == nil ? "Cancel" : "Done")
                            .foregroundStyle(Color.primary)
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .disabled(isOpening)
                    .accessibilityIdentifier("community-external-link-cancel")
                }
                .padding()
                .background(.bar)
            }
        }
        .presentationDetents(
            dynamicTypeSize.isAccessibilitySize || linkActions.simulatesInteractionOutcomes
                ? [.large] : [.medium, .large]
        )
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

/// A destination is an exact identifier, not prose to hyphenate. Keep the
/// original selectable string while allowing native character wrapping.
private struct CommunityDestinationHostname: UIViewRepresentable {
    let host: String
    @ScaledMetric(relativeTo: .body) private var fontSize = 17.0

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.dataDetectorTypes = []
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.textContainer.lineBreakMode = .byCharWrapping
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byCharWrapping
        paragraph.hyphenationFactor = 0
        paragraph.usesDefaultHyphenation = false
        let text = NSAttributedString(string: host, attributes: [
            .font: UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular),
            .foregroundColor: UIColor.label,
            .paragraphStyle: paragraph
        ])
        if uiView.attributedText?.isEqual(to: text) != true {
            let selection = uiView.text == host ? uiView.selectedRange : NSRange(location: 0, length: 0)
            uiView.attributedText = text
            uiView.selectedRange = selection
        }
        uiView.accessibilityLabel = "Destination domain, \(host)"
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        return uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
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
                    Button {
                        complete(.shareFailed(kind: request.kind))
                    } label: {
                        Text("Simulate Sharing Failure")
                            .foregroundStyle(Color.primary)
                    }
                    .buttonStyle(.bordered)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("community-fixture-share-failure")
                    Button {
                        complete(.shareCompleted(kind: request.kind))
                    } label: {
                        Text("Simulate Sharing Completion")
                            .foregroundStyle(Color.primary)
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
                Button(role: .cancel) {
                    complete(.shareCancelled(kind: request.kind))
                } label: {
                    Text("Cancel")
                        .foregroundStyle(Color.primary)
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
