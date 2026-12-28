import SwiftUI
import WaniKaniCore

struct ProgressAnswerAccuracyCard: View {
    let accuracy: ProgressAnswerAccuracy
    let isStale: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppCard {
            Text("Answer Accuracy")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ProgressCoverageNote(source: .reviewStatistics, isStale: isStale)
                .accessibilityIdentifier("progress-accuracy-coverage")

            if accuracy.groups.isEmpty {
                Text("No answer counts are available. Pull down to refresh Progress.")
                    .font(.subheadline)
                    .accessibilityIdentifier("progress-accuracy-empty")
            } else {
                scoreRow("Meaning", score: accuracy.meaning)
                scoreRow("Reading", score: accuracy.reading)
                Divider()
                DisclosureGroup {
                    ForEach(accuracy.groups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(WKColor.forSubjectType(group.id.rawValue))
                                    .frame(width: 10, height: 10)
                                    .accessibilityHidden(true)
                                Text(group.title)
                                    .font(.headline)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            scoreRow("Meaning", score: group.meaning, group: group)
                            if group.hasReadingQuestions {
                                scoreRow("Reading", score: group.reading, group: group)
                            } else {
                                Text("Meaning questions only")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                            }
                        }
                        .padding(.vertical, 8)
                    }
                } label: {
                    Text("Accuracy by subject type")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .accessibilityIdentifier("progress-accuracy-breakdown")
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func scoreRow(
        _ title: String, score: ProgressAnswerAccuracy.Score, group: ProgressAnswerAccuracy.Group? = nil
    ) -> some View {
        let percentage = score.percentage
        let isLowest = group != nil && percentage != nil && percentage == accuracy.lowestPercentage
        let counts = percentage == nil
            ? "No answers"
            : "\(score.correct.formatted()) of \(score.total.formatted()) correct"
        let context = group.map { "\($0.title), " } ?? ""
        let rate = percentage.map { ", \($0) percent" } ?? ""
        return VStack(alignment: .leading, spacing: 3) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text(title).fontWeight(.medium)
                    Spacer(minLength: 8)
                    Text(counts).foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    if let percentage { Text("\(percentage)%").bold() }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).fontWeight(.medium)
                    if let percentage { Text("\(percentage)%").bold() }
                    Text(counts).foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            }
            if isLowest {
                Label("Lowest accuracy", systemImage: "arrow.down.circle")
                    .font(.caption.weight(.semibold))
            }
        }
        .font(.subheadline.monospacedDigit())
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(context)\(title), \(counts)\(rate)" + (isLowest ? ", lowest accuracy" : ""))
        .accessibilityIdentifier("progress-accuracy-\(group?.id.rawValue ?? "overall")-\(title.lowercased())")
    }
}

private extension ProgressAnswerAccuracy.Group {
    var title: String {
        switch id {
        case .radical: "Radicals"
        case .kanji: "Kanji"
        case .vocabulary: "Vocabulary"
        case .kanaVocabulary: "Kana Vocabulary"
        }
    }
}
