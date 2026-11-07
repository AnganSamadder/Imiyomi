import SwiftUI
import WaniKaniCore

extension SubjectSearchType {
    var searchDisplayName: String {
        switch self {
        case .radical: "Radicals"
        case .kanji: "Kanji"
        case .vocabulary: "Vocabulary"
        case .kanaVocabulary: "Kana vocabulary"
        }
    }
}

extension SubjectSearchFilter {
    var searchDescription: String {
        let type = type?.searchDisplayName ?? "All subject types"
        let level = level.map { "Level \($0)" } ?? "All levels"
        return "\(type) · \(level)"
    }
}

struct SubjectSearchFiltersView: View {
    let filter: SubjectSearchFilter
    let update: (SubjectSearchFilter) -> Void

    var body: some View {
        AppCard {
            Text("Refine search").font(.headline)
            Picker("Subject type", selection: Binding(
                get: { filter.type },
                set: { update(SubjectSearchFilter(type: $0, level: filter.level)) }
            )) {
                Text("All subject types").tag(nil as SubjectSearchType?)
                ForEach(SubjectSearchType.allCases, id: \.self) { type in
                    Text(type.searchDisplayName).tag(Optional(type))
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("subject-search-type-filter")
            Picker("Level", selection: Binding(
                get: { filter.level },
                set: { update(SubjectSearchFilter(type: filter.type, level: $0)) }
            )) {
                Text("All levels").tag(nil as Int?)
                ForEach(1...60, id: \.self) { level in
                    Text("Level \(level)").tag(Optional(level))
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("subject-search-level-filter")
            if filter != .all {
                Button("Clear filters") { update(.all) }
                    .accessibilityIdentifier("subject-search-clear-filters")
            }
            Text("Tap Search to apply your query and filters. SRS filters are unavailable because this catalog "
                + "does not establish complete, current SRS stages.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
