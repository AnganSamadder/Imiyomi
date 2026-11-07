import SwiftUI

enum SubjectContextualHelpContext: String, CaseIterable {
    case browse
    case search

    var includesSearchGuidance: Bool {
        self == .search
    }

    var accessibilityIdentifier: String {
        "subject-help-\(rawValue)"
    }

    var accessibilityHint: String {
        switch self {
        case .browse:
            "Explains WaniKani radicals, kanji, and vocabulary"
        case .search:
            "Explains WaniKani subject types and search behavior"
        }
    }
}

struct SubjectContextualHelpSectionTitle: View {
    let icon: String
    let text: String
    let context: SubjectContextualHelpContext

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var layout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        } else {
            AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        }
    }

    var body: some View {
        layout {
            AppSectionTitle(icon: icon, text: text)
            SubjectContextualHelpButton(context: context)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SubjectContextualHelpButton: View {
    let context: SubjectContextualHelpContext

    @State private var isShowingHelp = false

    var body: some View {
        Button {
            isShowingHelp = true
        } label: {
            Label("Help", systemImage: "questionmark.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .frame(minHeight: 44)
                .padding(.horizontal, 14)
                .background(Color(.tertiarySystemBackground))
                .clipShape(.rect(cornerRadius: AppTheme.cardRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: AppTheme.cardRadius)
                        .stroke(.primary.opacity(0.35), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Subject help")
        .accessibilityHint(context.accessibilityHint)
        .accessibilityIdentifier(context.accessibilityIdentifier)
        .sheet(isPresented: $isShowingHelp) {
            SubjectContextualHelpView(context: context)
        }
    }
}

private struct SubjectContextualHelpView: View {
    let context: SubjectContextualHelpContext

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("How subjects work")
                        .font(.title2.bold())

                    Text("WaniKani has three subject families. Their colors and question types stay consistent across browsing and study.")
                        .font(.body)
                        .foregroundStyle(.secondary)

                    subjectGuide(
                        title: "Radicals",
                        explanation: "Blue items ask for one answer: the radical's name.",
                        object: "radical"
                    )
                    subjectGuide(
                        title: "Kanji",
                        explanation: "Pink items ask for meaning and reading separately. A kanji can have more than one reading.",
                        object: "kanji"
                    )
                    subjectGuide(
                        title: "Vocabulary",
                        explanation: "Purple items ask for meaning and reading separately.",
                        object: "vocabulary"
                    )

                    if context.includesSearchGuidance {
                        searchGuide
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Subject Help")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: dismiss.callAsFunction)
                        .accessibilityIdentifier("subject-help-done")
                }
            }
        }
        .accessibilityIdentifier("subject-help-sheet-\(context.rawValue)")
    }

    private func subjectGuide(title: String, explanation: String, object: String) -> some View {
        AppCard {
            HStack(spacing: 8) {
                Image(systemName: "circle.fill")
                    .foregroundStyle(WKColor.forSubjectType(object))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
            Text(explanation)
                .font(.body)
        }
        .accessibilityElement(children: .combine)
    }

    private var searchGuide: some View {
        AppCard {
            Label("Search", systemImage: "magnifyingglass")
                .font(.headline)
            Text("Search checks characters, official slugs, meanings, auxiliary meanings, every reading, and parts of speech.")
                .font(.body)
            Text("A result card shows the primary reading, but another accepted or alternate reading can still match your query.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("subject-help-search-guidance")
    }
}
