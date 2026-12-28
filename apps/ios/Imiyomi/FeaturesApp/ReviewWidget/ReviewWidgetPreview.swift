#if DEBUG
import SwiftUI

enum ReviewWidgetSample: String, CaseIterable {
    case due = "Due now"
    case upcoming = "Caught up"
    case empty = "Nothing scheduled"
    case stale = "Out of date"
    case unavailable = "No data"

    func snapshot(at now: Date) -> ReviewWidgetSnapshot? {
        switch self {
        case .due, .upcoming:
            let nextHour = Calendar.current.dateInterval(of: .hour, for: now)?.end
            return ReviewWidgetSnapshot(dueCount: self == .due ? 18 : 0, nextBatch: nextHour, updatedAt: now)
        case .empty:
            return ReviewWidgetSnapshot(dueCount: 0, nextBatch: nil, updatedAt: now)
        case .stale:
            return ReviewWidgetSnapshot(dueCount: 18, nextBatch: nil, updatedAt: now.addingTimeInterval(-7200))
        case .unavailable:
            return nil
        }
    }

    func entry(at now: Date) -> ReviewWidgetEntry {
        ReviewWidgetEntry.timeline(snapshot: snapshot(at: now), at: now).first
            ?? ReviewWidgetEntry(date: now, state: .unavailable)
    }
}

// Imiyomi scheme, Debug launch arguments on an isolated Simulator:
// -UITesting -FixtureAccount -FixtureAccountAuthenticated -FixtureAccountScenario activeMidLevel
// Set WANIKANI_UI_TESTING=1, WANIKANI_NETWORK_DENY_ALL=1 and IMIYOMI_EPHEMERAL_FIXTURE=1.
// Open Settings → Review Widget.
struct ReviewWidgetPreview: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var sample = ReviewWidgetSample.due
    @State private var previewDate = Date.now
    @State private var hideDetails = false

    var body: some View {
        AppScreen(title: "Review Widget", showsHeader: false) {
            AppSectionTitle(icon: "rectangle.grid.1x2", text: "Medium widget")
            ReviewWidgetFace(entry: sample.entry(at: previewDate))
                .redacted(reason: hideDetails ? .privacy : [])
                .padding(16)
                .frame(maxWidth: 364, minHeight: 158, alignment: .leading)
                .background { ReviewWidgetBackground() }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .frame(maxWidth: .infinity)
            Text("This preview uses sample data. It can’t be added to your Home Screen yet.")
                .font(.footnote)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                .accessibilityIdentifier("review-widget-preview-note")
            AppCard {
                LabeledContent("Sample") {
                    Picker("Sample", selection: $sample) {
                        ForEach(ReviewWidgetSample.allCases, id: \.self) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("review-widget-sample")
                }
                .frame(minHeight: 44)
                Divider()
                Toggle("Hide review details", isOn: $hideDetails)
                    .accessibilityIdentifier("review-widget-privacy")
                if sample == .stale || sample == .unavailable {
                    Divider()
                    Button("Refresh sample", systemImage: "arrow.clockwise") {
                        previewDate = .now
                        sample = .due
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("review-widget-refresh")
                }
            }
        }
        .navigationTitle("Review Widget")
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
