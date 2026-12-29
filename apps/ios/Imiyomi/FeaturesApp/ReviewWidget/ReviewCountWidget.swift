#if DEBUG
import SwiftUI
import WidgetKit

extension ReviewWidgetEntry: TimelineEntry {}

// This configuration is for previews only. A future extension needs its own entry
// point and a provisioned App Group. From a confirmed DashboardForecast, publish
// availableReviewsCount and the first nonempty future hour with the observation
// time. Clear the snapshot on account changes and reload the timeline on both.
// Keep the gallery synthetic and the placeholder free of private values.
struct ReviewCountWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ImiyomiReviewCount", provider: ReviewWidgetProvider()) { entry in
            ReviewWidgetFace(entry: entry)
                .containerBackground(for: .widget) { ReviewWidgetBackground() }
        }
        .configurationDisplayName("Reviews")
        .description("See how many reviews are due and when the next batch arrives.")
        .supportedFamilies([.systemMedium])
    }
}

private struct ReviewWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReviewWidgetEntry {
        ReviewWidgetEntry(date: .now, state: .hidden)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (ReviewWidgetEntry) -> Void) {
        completion(ReviewWidgetSample.due.entry(at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<ReviewWidgetEntry>) -> Void) {
        let now = Date.now
        let snapshot = ReviewWidgetSample.due.snapshot(at: now)
        completion(Timeline(entries: ReviewWidgetEntry.timeline(snapshot: snapshot, at: now), policy: .never))
    }
}

struct ReviewWidgetBackground: View {
    @AppAppearance private var appearance

    var body: some View { appearance.cardBackground }
}

struct ReviewWidgetFace: View {
    let entry: ReviewWidgetEntry
    @AppAppearance private var appearance
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.calendar) private var calendar

    var body: some View {
        switch entry.displayState(redacted: !redactionReasons.isEmpty) {
        case .hidden:
            // A privacy-sensitive combined element also masks its children's
            // accessibility labels. Only this static replacement opts out.
            VStack(alignment: .leading, spacing: 4) {
                title
                Label("Details hidden", systemImage: "lock.fill")
                    .font(.subheadline)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Reviews. Details hidden.")
            .accessibilityIdentifier("review-widget-face")
            .unredacted()
        case .current(let snapshot):
            summary {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(snapshot.dueCount, format: .number)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                    Text("due now").font(.headline)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(snapshot.dueCount) due now")
                if let next = snapshot.nextBatch {
                    Text("Next batch \(timestamp(next))")
                } else {
                    Text("No upcoming reviews")
                }
                updated(timestamp(snapshot.updatedAt))
            }
        case .stale(let date):
            summary {
                Text("Out of date").font(.title2.bold())
                Text("Open Imiyomi to refresh.")
                updated(date.formatted(date: .abbreviated, time: .shortened))
            }
        case .unavailable:
            summary {
                Text("No review data").font(.title2.bold())
                Text("Open Imiyomi to sync.")
            }
        }
    }

    private var title: some View {
        Label("Reviews", systemImage: "flame.fill")
            .font(.headline)
            .foregroundStyle(renderingMode == .fullColor ? appearance.accent : Color.primary)
            .widgetAccentable()
    }

    private func updated(_ time: String) -> some View {
        Text("Updated \(time)")
            .font(.footnote)
            .foregroundStyle(renderingMode == .fullColor ? AppTheme.secondaryText(for: colorScheme) : Color.primary)
    }

    private func summary<Details: View>(@ViewBuilder details: () -> Details) -> some View {
        let content = VStack(alignment: .leading, spacing: 4) {
            title
            details()
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)

        return ViewThatFits(in: .vertical) {
            content.fixedSize(horizontal: false, vertical: true)
            // Keep the entire summary on compact widget hosts. The scrollable
            // in-app preview can expand to the full accessibility text size.
            content.dynamicTypeSize(...DynamicTypeSize.large)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("review-widget-face")
        .privacySensitive()
    }

    private func timestamp(_ date: Date) -> String {
        let sameDay = calendar.isDate(date, inSameDayAs: entry.date)
        return date.formatted(date: sameDay ? .omitted : .abbreviated, time: .shortened)
    }
}

#Preview("Reviews", as: .systemMedium) {
    ReviewCountWidget()
} timelineProvider: {
    ReviewWidgetProvider()
}
#endif
