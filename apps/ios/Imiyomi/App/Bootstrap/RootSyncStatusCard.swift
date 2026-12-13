import SwiftUI

struct RootSyncStatusCard: View {
    let message: String
    @Environment(\.colorScheme) private var colorScheme
    @State private var showsWaitHelp = false

    var body: some View {
        AppCard {
            HStack {
                ProgressView()
                    .accessibilityHidden(true)
                Text(message)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
                    .accessibilityIdentifier("authentication-sync-stage")
            }
            if showsWaitHelp {
                Text("The first sync can take a while to download radicals, kanji, and vocabulary. "
                    + "Keep Imiyomi open and stay connected. If sync fails, you can retry here.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("authentication-sync-wait-help")
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            showsWaitHelp = true
        }
    }
}
