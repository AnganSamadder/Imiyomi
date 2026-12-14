import Foundation
import SwiftUI

struct ForecastDayDetailView: View {
    let detail: DashboardForecastDayDetail
    let dayLabel: String
    let showPriorityReviews: Bool
    let theme: DashboardForecastTheme
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.appColorTheme) private var appColorTheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var palette: AppPalette {
        appColorTheme.palette(for: colorScheme, contrast: colorSchemeContrast)
    }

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
                        AppMetricTile(label: "New", value: "\(detail.incomingCount)", tint: palette.accent)
                        if showPriorityReviews {
                            AppMetricTile(
                                label: "Priority",
                                value: "\(detail.apprenticeIncomingCount)",
                                tint: WKColor.warning
                            )
                        }
                        AppMetricTile(label: "Total", value: "\(detail.cumulativeCount)", tint: palette.accent)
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
                                    .tint(palette.accent)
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
            .background(palette.screenBackground)
            .toolbarBackground(palette.screenBackground, for: .navigationBar)
            .navigationTitle("\(dayLabel) Forecast")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onDismiss)
                }
            }
        }
        .tint(palette.accent)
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
