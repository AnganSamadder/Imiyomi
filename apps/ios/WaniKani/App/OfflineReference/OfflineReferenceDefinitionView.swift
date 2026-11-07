import SwiftUI
import WaniKaniCore

/// Snapshot text only: no audio, remote image, account or mutation dependencies.
struct OfflineReferenceDefinitionView: View {
    let subject: SubjectSnapshot

    var body: some View {
        AppScreen(title: subject.characters ?? subject.primaryMeaning ?? subject.slug,
                  subtitle: SubjectDetailIdentityPresentation(subject: subject).contextText) {
            AppCard {
                Label("Saved definition", systemImage: "lock.fill").font(.headline)
                Text("This definition comes from the saved reference. Personal notes, synonyms and SRS status are not included.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            meaningContent
            if subject.object != "radical" { readingContent }
            if !subject.partsOfSpeech.isEmpty {
                AppSectionTitle(icon: "textformat", text: "Parts of speech")
                AppCard { Text(subject.partsOfSpeech.joined(separator: ", ")) }
            }
            if !subject.contextSentences.isEmpty {
                AppSectionTitle(icon: "text.quote", text: "Context sentences")
                AppCard {
                    ForEach(Array(subject.contextSentences.enumerated()), id: \.offset) { _, sentence in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(sentence.ja)
                            Text(sentence.en).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            AppCard {
                Label("Assets unavailable offline", systemImage: "speaker.slash")
                    .font(.headline)
                Text(subject.object == "radical" && subject.characters == nil
                     ? "The image for this radical was not downloaded. Its saved name and text are shown here."
                     : "Pronunciation audio and stroke or pitch assets were not downloaded.")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("offline-reference-missing-assets")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("offline-reference-definition-\(subject.id)")
    }

    private var meaningContent: some View {
        Group {
            AppSectionTitle(icon: "character.book.closed", text: subject.object == "radical" ? "Name" : "Meaning")
            AppCard {
                ForEach(Array(subject.meanings.enumerated()), id: \.offset) { _, meaning in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(meaning.meaning).font(meaning.primary ? .headline : .body)
                        Text(StudyContentLabels.answerRole(primary: meaning.primary, accepted: meaning.acceptedAnswer))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                explanation(subject.meaningMnemonic,
                            title: StudyContentLabels.mnemonicTitle(for: .meaning, subjectObject: subject.object))
                if let hint = subject.meaningHint, !hint.isEmpty { explanation(hint, title: "Hint") }
            }
        }
    }

    private var readingContent: some View {
        Group {
            AppSectionTitle(icon: "textformat.abc", text: "Reading")
            AppCard {
                if subject.readings.isEmpty {
                    Text("No reading is included in this saved definition.")
                } else { StudyReadingsContent(readings: subject.readings) }
                explanation(subject.readingMnemonic,
                            title: StudyContentLabels.mnemonicTitle(for: .reading, subjectObject: subject.object))
                if let hint = subject.readingHint, !hint.isEmpty { explanation(hint, title: "Hint") }
            }
        }
    }

    private func explanation(_ text: String?, title: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline.weight(.semibold))
            if let text, !text.isEmpty { WKMarkupText(text: text) }
            else { Text("This text was not included in the saved definition.").foregroundStyle(.secondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
