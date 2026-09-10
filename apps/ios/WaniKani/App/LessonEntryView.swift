import SwiftUI
import WaniKaniCore

/// The current root leaves Today and Search available independently. Only this
/// Lesson route requires the original synchronized or read-only cached flow.
@MainActor
struct LessonEntryView: View {
    @ObservedObject var account: AccountRuntime
    @ObservedObject private var authentication: AuthenticationManager
    let onReturnToToday: () -> Void
    let onOpenAccount: () -> Void

    init(account: AccountRuntime, onReturnToToday: @escaping () -> Void,
         onOpenAccount: @escaping () -> Void) {
        self.account = account
        authentication = account.authentication
        self.onReturnToToday = onReturnToToday
        self.onOpenAccount = onOpenAccount
    }

    private var ownerIdentity: String {
        "\(account.session.revision)-\(authentication.isAuthenticated)"
    }

    var body: some View {
        Group {
            if !authentication.isAuthenticated {
                AppScreen(title: "Lessons", subtitle: "Sign in to prepare your account") {
                    AppPrimaryButton(title: "Open Account", action: onOpenAccount)
                }
            } else {
                switch account.bootstrapState {
                case .idle:
                    loading("Preparing account...")
                case .syncing(let message):
                    loading(message)
                case .ready:
                    if let model = account.lessonViewModel {
                        LessonSessionView(viewModel: model, onReturnToToday: onReturnToToday)
                            .environmentObject(account.lessonAudio)
                            .id(ObjectIdentifier(model))
                    }
                case .cached(let snapshot, let presentation):
                    CachedRootAppFlowView(snapshot: snapshot, presentation: presentation.cached,
                        syncFailureMessage: presentation.syncFailureMessage,
                        onRetrySync: retry, onSignOut: signOut)
                case .failed(let failure, let retainedPresentation):
                    let presentation = retainedPresentation ?? account.cachedRecoveryPresentation(failure: failure)
                    AppScreen(title: "Lessons", subtitle: "Account recovery") {
                        CachedContinuationRecoveryView(syncFailureMessage: presentation.syncFailureMessage,
                            presentation: presentation.recovery, onRetrySync: retry,
                            onContinueWithCachedData: account.continueWithCachedLessons,
                            onSignOut: signOut)
                    }
                }
            }
        }
        .task(id: ownerIdentity) {
            if authentication.isAuthenticated { await account.openLessons() }
            else { account.closeLessons() }
        }
        .onDisappear { account.closeLessons() }
        .accessibilityIdentifier("lesson-account-entry")
    }

    private func loading(_ message: String) -> some View {
        AppScreen(title: "Lessons", subtitle: "Preparing your account") {
            AppCard {
                ProgressView()
                Text(message).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func retry() { Task { await account.openLessons(force: true) } }

    private func signOut() {
        _ = account.coordinator.signOut()
        // The existing Account recovery retains a failed cleanup/delete intent.
        onOpenAccount()
    }
}
