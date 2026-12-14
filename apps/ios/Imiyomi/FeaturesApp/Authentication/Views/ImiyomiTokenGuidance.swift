import SwiftUI

struct ImiyomiTokenGuidance: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Keep your API token private. Imiyomi never needs your WaniKani password.")
            Text("A read-only token lets you browse. Connecting doesn’t check write permissions.")

            Text("Which write permissions do I need?")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Lessons require permission to start assignments.")
            Text("Submitting answers requires permission to create reviews.")
            Text("For notes and synonyms, allow creating new study materials or updating existing ones.")

            Text("When you submit lessons, reviews or edits, you change your WaniKani account.")
                .fontWeight(.semibold)
                .accessibilityIdentifier("token-account-effects")
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
    }
}
