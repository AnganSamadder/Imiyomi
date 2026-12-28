import SwiftUI

struct ReviewSessionFiltersSection: View {
    @Environment(\.colorScheme) private var colorScheme
    let levels: [Int]
    let matchingCount: Int
    @Binding var filter: ReviewSessionFilter
    @Binding var isExpanded: Bool

    var body: some View {
        Section {
            DisclosureGroup(isExpanded: $isExpanded) {
                Picker("Subject type", selection: $filter.kind) {
                    ForEach(ReviewSessionFilter.Kind.allCases, id: \.self) { kind in
                        Text(kind.rawValue).tag(kind)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("review-filter-type")

                let lowerLevels = levels.filter { $0 <= (filter.maximumLevel ?? .max) }
                let upperLevels = levels.filter { $0 >= (filter.minimumLevel ?? .min) }
                levelPicker("From", levels: lowerLevels, selection: $filter.minimumLevel)
                    .accessibilityIdentifier("review-filter-minimum")
                levelPicker("Through", levels: upperLevels, selection: $filter.maximumLevel)
                    .accessibilityIdentifier("review-filter-maximum")
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Filter by type or level")
                    if filter != ReviewSessionFilter() {
                        Text(summary)
                            .font(.subheadline)
                            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                    }
                }
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("review-filter-disclosure")
            }
            if matchingCount == 0 {
                Text("No due subjects match these filters.")
                    .accessibilityIdentifier("review-filter-empty")
            }
            if filter != ReviewSessionFilter() {
                Button("Clear filters") { filter = ReviewSessionFilter() }
                    .accessibilityIdentifier("review-filter-clear")
            }
        }
    }

    private var summary: String {
        let type = filter.kind.rawValue
        switch (filter.minimumLevel, filter.maximumLevel) {
        case let (low?, high?) where low == high: return "\(type) · Level \(low)"
        case let (low?, high?): return "\(type) · Levels \(low)–\(high)"
        case let (low?, nil): return "\(type) · Level \(low) and up"
        case let (nil, high?): return "\(type) · Through level \(high)"
        case (nil, nil): return type
        }
    }

    private func levelPicker(_ title: String, levels: [Int], selection: Binding<Int?>) -> some View {
        Picker(title, selection: selection) {
            Text("Any level").tag(nil as Int?)
            ForEach(levels, id: \.self) { level in
                Text("Level \(level)").tag(Optional(level))
            }
        }
        .pickerStyle(.menu)
    }
}
