import SwiftUI
import WaniKaniCore

enum StudyContentFamily {
    case meaning
    case reading
}

/// Section context supplies the family name; children label only new information.
enum StudyContentLabels {
    static let readingCorrection = "That’s the meaning. Try the Japanese reading."
    static let meaningCorrection = "That’s the reading. Try the English meaning."

    static func title(for family: StudyContentFamily, subjectObject: String) -> String {
        family == .reading ? "Reading" : (subjectObject == "radical" ? "Name" : "Meaning")
    }

    static func mnemonicTitle(
        for family: StudyContentFamily,
        subjectObject: String,
        nested: Bool = false
    ) -> String {
        let kind = ["vocabulary", "kana_vocabulary"].contains(subjectObject) ? "Explanation" : "Mnemonic"
        if nested || subjectObject == "radical" { return kind }
        return "\(title(for: family, subjectObject: subjectObject)) \(kind)"
    }

    static func readingType(_ type: String?) -> String? {
        guard let type = type?.trimmingCharacters(in: .whitespacesAndNewlines), !type.isEmpty else { return nil }
        switch type.lowercased() {
        case "onyomi": return "On’yomi"
        case "kunyomi": return "Kun’yomi"
        case "nanori": return "Nanori"
        default: return type.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    static func answerRole(primary: Bool, accepted: Bool) -> String {
        guard accepted else { return "Not Accepted" }
        return primary ? "Primary" : "Also Accepted"
    }
}

struct StudyReadingPresentation: Identifiable, Equatable {
    let reading: ReadingSnapshot
    let statusLabel: String?

    init(reading: ReadingSnapshot, showsOrdinaryStatus: Bool) {
        self.reading = reading
        statusLabel = showsOrdinaryStatus || !reading.acceptedAnswer
            ? StudyContentLabels.answerRole(primary: reading.primary, accepted: reading.acceptedAnswer)
            : nil
    }

    var statusIdentifier: String {
        !reading.acceptedAnswer ? "rejected" : (reading.primary ? "primary" : "accepted")
    }

    var id: String { "\(statusIdentifier)-\(reading.reading)-\(reading.type ?? "untyped")" }

    var accessibilityLabel: String {
        [reading.reading, StudyContentLabels.readingType(reading.type),
         StudyContentLabels.answerRole(primary: reading.primary, accepted: reading.acceptedAnswer)]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

struct StudyReadingGroup: Identifiable, Equatable {
    let id: String
    let title: String?
    var readings: [StudyReadingPresentation]

    static func make(from readings: [ReadingSnapshot]) -> [Self] {
        var groups: [Self] = []
        for reading in readings {
            let title = StudyContentLabels.readingType(reading.type)
            let id = title ?? "untyped"
            let presentation = StudyReadingPresentation(reading: reading, showsOrdinaryStatus: readings.count > 1)
            if let index = groups.firstIndex(where: { $0.id == id }) {
                groups[index].readings.append(presentation)
            } else {
                groups.append(Self(id: id, title: title, readings: [presentation]))
            }
        }
        return groups
    }
}

/// Shared answer/type/status hierarchy for flat study and definition screens.
struct StudyReadingsContent: View {
    let readings: [ReadingSnapshot]
    var identifierPrefix = "study-reading-row"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(StudyReadingGroup.make(from: readings)) { group in
                VStack(alignment: .leading, spacing: 8) {
                    if let title = group.title {
                        Text(title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(group.readings) { presentation in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(japanese: presentation.reading.reading)
                                .font(presentation.reading.primary ? .body.weight(.semibold) : .body)
                                .fixedSize(horizontal: false, vertical: true)
                            if let status = presentation.statusLabel {
                                Text(status)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(presentation.accessibilityLabel)
                        .accessibilityIdentifier(
                            "\(identifierPrefix)-\(presentation.statusIdentifier)-\(presentation.reading.reading)"
                        )
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
