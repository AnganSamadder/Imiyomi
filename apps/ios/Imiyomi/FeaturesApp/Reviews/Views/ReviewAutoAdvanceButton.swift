import SwiftUI

/// Only the delay belongs to the view. Once committed, Next has the same
/// account-scoped lifetime as a tap, even after feedback leaves the screen.
@MainActor
struct ReviewAutoAdvanceButton: View {
    let attemptID: UUID
    let sendsReview: Bool
    let viewModel: ReviewSessionViewModel
    let audioService: AudioPlaybackService
    @State private var seconds = 2

    var body: some View {
        Button(action: viewModel.cancelAutoAdvance) {
            Label(sendsReview ? "Sending in \(seconds)s · Pause" : "Next in \(seconds)s · Pause",
                  systemImage: "pause.circle")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.primary)
                .monospacedDigit()
                .padding(.horizontal, AppTheme.screenPadding)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier("review-auto-advance-pause")
        .accessibilityHint("Stay on this answer until you choose to continue.")
        .task(id: attemptID) {
            do {
                try await Task.sleep(for: .seconds(1))
                seconds = 1
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            guard !Task.isCancelled, viewModel.autoAdvanceAttemptID == attemptID else { return }
            // Let long or failed pronunciation playback keep its controls.
            if let url = viewModel.pronunciationAudioURL,
               audioService.currentURL == url || audioService.playbackErrorURL == url {
                viewModel.cancelAutoAdvance()
                return
            }
            Task { await viewModel.advanceAutomatically(attemptID: attemptID) }
        }
    }
}
