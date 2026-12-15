import SwiftUI

enum WaniKaniExternalDestination: String, CaseIterable, Hashable, Sendable {
    case accountSettings
    case apiTokens
    case appSettings
    case community
    case knowledgeGuide

    var title: String {
        switch self {
        case .accountSettings: "Account Settings"
        case .apiTokens: "Manage API Tokens"
        case .appSettings: "Website Study Settings"
        case .community: "WaniKani Community"
        case .knowledgeGuide: "WaniKani Knowledge Guide"
        }
    }

    var detail: String {
        switch self {
        case .accountSettings:
            "Manage your email, profile, and account on WaniKani."
        case .apiTokens:
            "Create or revoke personal access tokens on WaniKani."
        case .appSettings:
            "Manage lesson and review preferences on the WaniKani website."
        case .community:
            "Read and join discussions on the official forum in your browser."
        case .knowledgeGuide:
            "Open WaniKani’s official help and learning guide."
        }
    }

    var systemImage: String {
        switch self {
        case .accountSettings: "person.crop.circle"
        case .apiTokens: "key.horizontal.fill"
        case .appSettings: "slider.horizontal.3"
        case .community: "person.3.fill"
        case .knowledgeGuide: "questionmark.circle.fill"
        }
    }

    var accessibilityIdentifier: String {
        "external-handoff-\(rawValue)"
    }

    fileprivate var absoluteURLString: String {
        switch self {
        case .accountSettings:
            "https://www.wanikani.com/settings/account"
        case .apiTokens:
            "https://www.wanikani.com/settings/personal_access_tokens"
        case .appSettings:
            "https://www.wanikani.com/settings/app"
        case .community:
            "https://community.wanikani.com/"
        case .knowledgeGuide:
            "https://knowledge.wanikani.com/"
        }
    }
}

enum SecureExternalHandoffPolicy {
    static func url(for destination: WaniKaniExternalDestination) -> URL? {
        URL(string: destination.absoluteURLString)
    }

    static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              url.user == nil,
              url.password == nil,
              url.port == nil else {
            return false
        }

        return WaniKaniExternalDestination.allCases
            .compactMap(Self.url(for:))
            .contains(url)
    }
}

enum SecureExternalHandoffFailure: Equatable, Sendable {
    case policyRejected
    case unavailable
}

enum SecureExternalHandoffState: Equatable, Sendable {
    case idle
    case opening(WaniKaniExternalDestination)
    case failed(WaniKaniExternalDestination, SecureExternalHandoffFailure)

    var isOpening: Bool {
        if case .opening = self { return true }
        return false
    }

    var isFailure: Bool {
        if case .failed = self { return true }
        return false
    }

    var failureTitle: String? {
        guard case .failed(let destination, _) = self else { return nil }
        return "Couldn’t Open \(destination.title)"
    }

    var failureMessage: String? {
        guard case .failed(let destination, let failure) = self else { return nil }
        switch failure {
        case .policyRejected:
            return "For your security, this destination was blocked because it is not an approved WaniKani address."
        case .unavailable:
            return "Your device could not open \(destination.title). You can try again or cancel."
        }
    }
}

struct SecureExternalHandoffTransition: Equatable, Sendable {
    let state: SecureExternalHandoffState
    let urlToOpen: URL?
}

enum SecureExternalHandoffFlow {
    static func begin(
        destination: WaniKaniExternalDestination,
        currentState: SecureExternalHandoffState,
        candidateURL: URL?
    ) -> SecureExternalHandoffTransition {
        guard !currentState.isOpening else {
            return SecureExternalHandoffTransition(state: currentState, urlToOpen: nil)
        }
        guard let candidateURL,
              candidateURL == SecureExternalHandoffPolicy.url(for: destination),
              SecureExternalHandoffPolicy.isAllowed(candidateURL) else {
            return SecureExternalHandoffTransition(
                state: .failed(destination, .policyRejected),
                urlToOpen: nil
            )
        }
        return SecureExternalHandoffTransition(
            state: .opening(destination),
            urlToOpen: candidateURL
        )
    }

    static func complete(
        destination: WaniKaniExternalDestination,
        accepted: Bool,
        currentState: SecureExternalHandoffState
    ) -> SecureExternalHandoffState {
        guard currentState == .opening(destination) else { return currentState }
        return accepted ? .idle : .failed(destination, .unavailable)
    }
}

private struct SecureExternalHandoffURLResolverKey: EnvironmentKey {
    static let defaultValue: @Sendable (WaniKaniExternalDestination) -> URL? = {
        SecureExternalHandoffPolicy.url(for: $0)
    }
}

extension EnvironmentValues {
    var secureExternalHandoffURLResolver: @Sendable (WaniKaniExternalDestination) -> URL? {
        get { self[SecureExternalHandoffURLResolverKey.self] }
        set { self[SecureExternalHandoffURLResolverKey.self] = newValue }
    }
}

enum SubjectExternalHandoffPolicy {
    private static let allowedRoutePrefixes: Set<String> = [
        "radicals", "kanji", "vocabulary", "kana-vocabulary"
    ]

    static func isAllowed(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              url.host?.lowercased() == "www.wanikani.com",
              url.user == nil,
              url.password == nil,
              url.port == nil,
              url.query == nil,
              url.fragment == nil else {
            return false
        }

        let components = url.pathComponents.filter { $0 != "/" }
        return components.count == 2 && allowedRoutePrefixes.contains(components[0])
    }
}

enum SubjectResurrectionHandoffPolicy {
    static func isAllowed(_ url: URL) -> Bool {
        SubjectExternalHandoffPolicy.isAllowed(url)
    }
}

struct SecureExternalHandoffButton: View {
    let destination: WaniKaniExternalDestination

    @Environment(\.openURL) private var openURL
    @Environment(\.secureExternalHandoffURLResolver) private var resolveURL
    @Environment(\.colorScheme) private var colorScheme
    @State private var isConfirming = false
    @State private var retryAttempt = 0
    @State private var handoffState: SecureExternalHandoffState = .idle
    @AccessibilityFocusState private var isOriginFocused: Bool

    var body: some View {
        Button {
            isConfirming = true
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: destination.systemImage)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(destination.title)
                        .font(.body.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(destination.detail)
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                if handoffState.isOpening {
                    ProgressView()
                        .accessibilityLabel("Opening \(destination.title)")
                } else {
                    Image(systemName: "arrow.up.right.square")
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens an official WaniKani website in your default browser")
        .accessibilityIdentifier(destination.accessibilityIdentifier)
        .accessibilityFocused($isOriginFocused)
        .disabled(handoffState.isOpening)
        .alert(
            "Open Official WaniKani Site?",
            isPresented: $isConfirming
        ) {
            Button("Continue in Browser") {
                openDestination()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This opens your default browser. Your API token and app session are never shared.")
        }
        .background {
            // An immediate rejection needs a new presenter while the old alert
            // dismisses. Keep the originating button and its focus stable.
            failureAlert(attempt: retryAttempt).id(retryAttempt)
        }
    }

    private func failureAlert(attempt: Int) -> some View {
        Color.clear
            .alert(
                handoffState.failureTitle ?? "Couldn’t Open WaniKani",
                isPresented: Binding(
                    get: { attempt == retryAttempt && handoffState.isFailure },
                    set: { presented in
                        if !presented, attempt == retryAttempt, handoffState.isFailure {
                            handoffState = .idle
                        }
                    }
                )
            ) {
                Button("Retry") {
                    guard attempt == retryAttempt else { return }
                    retryAttempt += 1
                    openDestination()
                }
                .accessibilityIdentifier("\(destination.accessibilityIdentifier)-retry")
                Button("Cancel", role: .cancel) {
                    handoffState = .idle
                    restoreOriginFocus()
                }
                .accessibilityIdentifier("\(destination.accessibilityIdentifier)-cancel")
            } message: {
                Text(handoffState.failureMessage ?? "The destination could not be opened.")
            }
    }

    private func openDestination() {
        let transition = SecureExternalHandoffFlow.begin(
            destination: destination,
            currentState: handoffState,
            candidateURL: resolveURL(destination)
        )
        handoffState = transition.state
        guard let url = transition.urlToOpen else { return }

        openURL(url) { accepted in
            Task { @MainActor in
                handoffState = SecureExternalHandoffFlow.complete(
                    destination: destination,
                    accepted: accepted,
                    currentState: handoffState
                )
                if accepted {
                    restoreOriginFocus()
                }
            }
        }
    }

    private func restoreOriginFocus() {
        Task { @MainActor in
            await Task.yield()
            isOriginFocused = true
        }
    }
}

struct SavedWorkGuidance: View {
    var body: some View {
        DisclosureGroup("How to check saved work") {
            VStack(alignment: .leading, spacing: 8) {
                Text("""
                    Return to Lessons or Reviews. If a submission is uncertain, use Check Status there. It \
                    checks WaniKani without sending the answer again.
                    """)
                Text("""
                    For an older review, open Saved Work in review history. Keep any unsent edits until \
                    you can confirm them. Signing out removes local copies.
                    """)
            }
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityIdentifier("account-saved-work-help")
    }
}

struct ConfirmedSignOutButton: View {
    let accessibilityIdentifier: String
    let onConfirm: @MainActor () -> Void

    @State private var isConfirming = false

    var body: some View {
        Button("Sign Out", role: .destructive) {
            isConfirming = true
        }
        .accessibilityIdentifier(accessibilityIdentifier)
        .alert(
            "Sign Out of Imiyomi?",
            isPresented: $isConfirming
        ) {
            Button("Sign Out and Clear Account Data", role: .destructive) {
                onConfirm()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("""
                This removes your token, downloaded account data, Saved Work, unfinished lessons and \
                drafts from this device. Unconfirmed answers may already be on WaniKani. Cancel and \
                use Check Status in Lessons or Reviews first. App preferences will stay on this device.
                """)
        }
    }
}

struct SecureSubjectExternalHandoffButton: View {
    let url: URL

    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @State private var isConfirming = false

    var body: some View {
        Button {
            isConfirming = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "safari.fill")
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("View on WaniKani")
                        .font(.body.weight(.semibold))
                    Text("Open the official subject page in your default browser.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right.square")
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this subject on the official WaniKani website")
        .accessibilityIdentifier("subject-detail-official-link")
        .confirmationDialog(
            "Open Official Subject Page?",
            isPresented: $isConfirming,
            titleVisibility: .visible
        ) {
            Button("Continue in Browser") {
                guard SubjectExternalHandoffPolicy.isAllowed(url) else { return }
                openURL(url)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This opens your default browser. Your API token and app session are never shared.")
        }
    }
}

struct SecureSubjectResurrectionHandoffButton: View {
    let subjectURL: URL

    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @State private var isConfirming = false

    var body: some View {
        Button {
            isConfirming = true
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Resurrect on WaniKani")
                        .font(.body.weight(.semibold))
                    Text("Open the official subject page, then choose Resurrect in Your Progression.")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right.square")
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the official WaniKani subject page in your default browser")
        .accessibilityIdentifier("subject-detail-resurrect")
        .confirmationDialog(
            "Open Resurrect on WaniKani?",
            isPresented: $isConfirming,
            titleVisibility: .visible
        ) {
            Button("Continue in Browser") {
                openDestination()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "This opens the official subject page without changing anything. WaniKani applies the change as soon as you choose Resurrect there. Your API token and app session are never shared."
            )
        }
    }

    private func openDestination() {
        guard SubjectResurrectionHandoffPolicy.isAllowed(subjectURL) else {
            return
        }
        openURL(subjectURL)
    }
}
