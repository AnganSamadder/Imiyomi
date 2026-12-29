import SwiftUI
import WaniKaniCore

struct LevelUpForecastView: View {
    @Environment(\.colorScheme) private var colorScheme
    let forecast: LevelUpForecast
    let referenceDate: Date
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if forecast.timing == .finalLevel {
                Label("Level 60 is the final level.", systemImage: "flag.checkered")
                    .font(.headline)
            } else {
                Text("Level-up forecast")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if let required = forecast.required, let remaining = forecast.remaining, remaining > 0 {
                    Text("\(remaining) more kanji to Guru")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("progress-forecast-target")
                    Text("Pass \(required) of \(forecast.kanjiProgress.total) kanji to reach 90%.")
                }
                if isStale {
                    Text("Retry the Progress refresh for an updated estimate.")
                } else {
                    timing
                    if !forecast.inReviews.isEmpty || !forecast.lessons.isEmpty
                        || !forecast.locked.isEmpty || !forecast.unknown.isEmpty {
                        details
                    }
                }
            }
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var timing: some View {
        switch forecast.timing {
        case .earliest(let date):
            let time = date <= referenceDate
                ? "After reviews due now" : date.formatted(date: .abbreviated, time: .shortened)
            Text("Earliest Level \(forecast.level + 1) · \(time)")
                .accessibilityIdentifier("progress-forecast-estimate")
            Text("Assumes immediate lessons and perfect, on-time reviews.")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            if !forecast.unknown.isEmpty {
                Text("Only known schedules are included. Other kanji could move this earlier.")
                    .font(.caption)
            }
        case .missingSchedule:
            Text("Some review times or radical requirements are missing. Sync and check Progress again.")
                .accessibilityIdentifier("progress-forecast-incomplete")
        case .incompleteCatalog:
            Text("You need 90% of this level’s kanji at Guru. Sync to verify the full list before estimating a date.")
                .accessibilityIdentifier("progress-forecast-catalog")
        case .needsSync:
            if forecast.kanjiProgress.total == 0 {
                Text("There are no saved kanji for this level. A forecast needs the level’s kanji and review times.")
            } else {
                Text("There isn’t enough saved level data to estimate a date. Check again after sync.")
            }
        case .stale:
            Text("Your last sync was over a day ago. Sync again to update the forecast.")
        case .vacation:
            Text("Reviews are paused for vacation. Check again after you resume and sync.")
        case .accessLimit(let limit):
            Text("Your saved account access ends at Level \(limit).")
        case .renewalNeeded:
            Text("The next level would fall beyond your current subscription. Check again after renewal.")
        case .targetReached:
            Text("You’ve met the kanji target. Sync to check your level.")
        case .finalLevel:
            EmptyView()
        }
    }

    private var details: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 10) {
                group("In reviews", forecast.inReviews, id: "reviews")
                group("Ready for lessons", forecast.lessons, id: "lessons")
                group("Locked kanji", forecast.locked, id: "locked")
                group("Radicals needed to unlock them", forecast.radicals, id: "radicals")
                group("Timing unknown", forecast.unknown, id: "unknown")
                Text("A kanji counts the first time it reaches Guru, even if it later drops a stage.")
                if case .earliest = forecast.timing {
                    Text("This assumes you take lessons as soon as they unlock and answer reviews correctly as soon as they’re due, even overnight.")
                        .accessibilityIdentifier("progress-forecast-assumptions")
                    Text("Calculated \(referenceDate.formatted(date: .abbreviated, time: .shortened)) from saved review times. Later waits use WaniKani’s usual intervals, accelerated for Levels 1 and 2.")
                }
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(forecast.required == nil ? "Saved kanji and timing" : "Remaining kanji and timing")
                .frame(minHeight: 44, alignment: .leading)
                .accessibilityIdentifier("progress-forecast-details")
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ items: [String], id: String) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                Text(items.joined(separator: " ")).font(.body)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("progress-forecast-\(id)")
        }
    }
}
