import Foundation
import SwiftUI

private extension DashboardForecastTheme {
    var tint: Color {
        switch self {
        case .bloodAndMatcha:
            Color(red: 0.08, green: 0.56, blue: 0.30)
        case .pastelProphecy:
            Color(red: 0.73, green: 0.42, blue: 0.76)
        case .crabCandy:
            Color(red: 0.93, green: 0.28, blue: 0.53)
        case .vintageCult:
            Color(red: 0.69, green: 0.45, blue: 0.20)
        }
    }
}

struct ForecastDayDetailView: View {
    let detail: DashboardForecastDayDetail
    let dayLabel: String
    let showPriorityReviews: Bool
    let theme: DashboardForecastTheme
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var metricLayout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        } else {
            AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Hourly Review Load")
                        .font(.title2.weight(.bold))
                    Text("New arrivals and total reviews due through each hour.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))

                    metricLayout {
                        AppMetricTile(label: "New", value: "\(detail.incomingCount)", tint: WKColor.kanji)
                        if showPriorityReviews {
                            AppMetricTile(
                                label: "Priority",
                                value: "\(detail.apprenticeIncomingCount)",
                                tint: WKColor.warning
                            )
                        }
                        AppMetricTile(label: "Total", value: "\(detail.cumulativeCount)", tint: WKColor.radical)
                    }

                    if detail.hours.isEmpty {
                        AppCard {
                            Text("No new reviews arrive this day")
                                .font(.headline.weight(.semibold))
                            Text("\(detail.cumulativeCount) reviews are due by the end of the day.")
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                        }
                    } else {
                        AppCard {
                            let barScale = DashboardForecastBarScale(buckets: detail.hours)

                            ForEach(Array(detail.hours.enumerated()), id: \.element.id) { index, hour in
                                if index > 0 {
                                    Divider()
                                }
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                                        Text(hour.availableAt.formatted(date: .omitted, time: .shortened))
                                            .font(.subheadline.weight(.semibold))
                                            .frame(minWidth: 72, alignment: .leading)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text("\(hour.incomingCount) new · \(hour.cumulativeCount) total")
                                                .font(.subheadline)
                                            if showPriorityReviews {
                                                Text("\(hour.apprenticeIncomingCount) Apprentice priority")
                                                    .font(.caption)
                                                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                        }
                                    }

                                    ProgressView(
                                        value: barScale.fraction(for: hour),
                                        total: 1
                                    )
                                    .tint(theme.tint)
                                    .accessibilityHidden(true)
                                }
                                .padding(.vertical, 4)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(hourAccessibilityLabel(hour))
                                .accessibilityIdentifier("dashboard-day-hour-\(index)")
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(AppTheme.screenBackground(for: colorScheme))
            .navigationTitle("\(dayLabel) Forecast")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityIdentifier("dashboard-day-forecast-detail")
    }

    private func hourAccessibilityLabel(_ hour: DashboardForecastHour) -> String {
        var parts = [
            hour.availableAt.formatted(date: .omitted, time: .shortened),
            "\(hour.incomingCount) new reviews"
        ]
        if showPriorityReviews {
            parts.append("\(hour.apprenticeIncomingCount) Apprentice priority")
        }
        parts.append("\(hour.cumulativeCount) total")
        return parts.joined(separator: ", ")
    }
}
