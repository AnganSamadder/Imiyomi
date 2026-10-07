import SwiftUI
import WaniKaniCore

struct ReviewHeatmapView: View {
    @ObservedObject var viewModel: ProgressHeatMapViewModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let daySlotSize: CGFloat = 44

    private var palette: ProgressHeatMapPalette {
        ProgressHeatMapPalette(theme: viewModel.configuration.theme, colorScheme: colorScheme)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Based on retained reviews and available lesson start dates. Earlier activity may be missing.")
                .font(.caption)
                .foregroundStyle(.secondary)
            modePicker
            navigationBar
            themeMenu
            heatMap
            intensityLegend
            periodSummary
            lockedSummary
                .id(ProgressViewportReachabilityPolicy.heatMapSelectionTarget)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Activity Heat Map")
    }

    private var modePicker: some View {
        Picker(
            "Heat Map Variant",
            selection: Binding(
                get: { viewModel.configuration.mode },
                set: viewModel.setMode
            )
        ) {
            ForEach(ProgressHeatMapMode.allCases) { mode in
                Text(mode.displayName).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("progress-heatmap-mode")
    }

    private var navigationBar: some View {
        HStack(spacing: 8) {
            Button {
                viewModel.navigate(by: -1)
            } label: {
                Label("Previous period", systemImage: "chevron.left")
            }
            .labelStyle(.iconOnly)
            .frame(minWidth: 44, minHeight: 44)
            .disabled(!viewModel.canNavigateBackward)
            .accessibilityValue(navigationAccessibilityValue(offset: -1))
            .accessibilityHint(navigationAccessibilityHint(offset: -1))
            .accessibilityIdentifier("progress-heatmap-previous")

            periodMenu
                .frame(maxWidth: .infinity)

            Button {
                viewModel.navigate(by: 1)
            } label: {
                Label("Next period", systemImage: "chevron.right")
            }
            .labelStyle(.iconOnly)
            .frame(minWidth: 44, minHeight: 44)
            .disabled(!viewModel.canNavigateForward)
            .accessibilityValue(navigationAccessibilityValue(offset: 1))
            .accessibilityHint(navigationAccessibilityHint(offset: 1))
            .accessibilityIdentifier("progress-heatmap-next")
        }
    }

    private var periodMenu: some View {
        Menu {
            switch viewModel.configuration.mode {
            case .month:
                ForEach(viewModel.availableMonthGroups) { group in
                    Section {
                        ForEach(group.months, id: \.self) { month in
                            Button {
                                viewModel.setMonth(month)
                            } label: {
                                if viewModel.selectedMonth == month {
                                    Label(monthLabel(month), systemImage: "checkmark")
                                } else {
                                    Text(monthLabel(month))
                                }
                            }
                        }
                    } header: {
                        Text(viewModel.formattedYear(group.year))
                    }
                }
            case .year:
                ForEach(viewModel.availableYearPeriodGroups) { group in
                    Section {
                        ForEach(group.periods, id: \.self) { period in
                            Button {
                                viewModel.setYearPeriod(period)
                            } label: {
                                if viewModel.configuration.yearPeriod == period {
                                    Label(yearPeriodLabel(period), systemImage: "checkmark")
                                } else {
                                    Text(yearPeriodLabel(period))
                                }
                            }
                        }
                    } header: {
                        Text(group.title)
                    }
                }
            }
        } label: {
            Label(currentPeriodLabel, systemImage: "calendar")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("Heat Map period")
        .accessibilityValue(currentPeriodLabel)
        .accessibilityHint("Choose a month, rolling year, or calendar year")
        .accessibilityIdentifier("progress-heatmap-period")
    }

    private var themeMenu: some View {
        Menu {
            ForEach(ProgressHeatMapTheme.allCases) { theme in
                Button {
                    viewModel.setTheme(theme)
                } label: {
                    if viewModel.configuration.theme == theme {
                        Label(theme.displayName, systemImage: "checkmark")
                    } else {
                        Text(theme.displayName)
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "paintpalette")
                Text("Theme")
                Spacer(minLength: 8)
                Text(viewModel.configuration.theme.displayName)
                    .foregroundStyle(AppTheme.primaryText(for: colorScheme))
                    .multilineTextAlignment(.trailing)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityLabel("Heat Map theme")
        .accessibilityValue(viewModel.configuration.theme.displayName)
        .accessibilityIdentifier("progress-heatmap-theme")
    }

    @ViewBuilder
    private var heatMap: some View {
        switch viewModel.configuration.mode {
        case .month:
            monthGrid
        case .year:
            yearGrid
        }
    }

    private var monthGrid: some View {
        VStack(spacing: 4) {
            LazyVGrid(columns: monthColumns, spacing: 0) {
                ForEach(orderedWeekdays) { weekday in
                    Text(weekday.symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: daySlotSize, height: 28)
                        .accessibilityHidden(true)
                }
                ForEach(viewModel.monthGridSlots) { slot in
                    daySlot(slot, showsDayNumber: true)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("progress-heatmap-month-grid")
    }

    private var yearGrid: some View {
        ScrollViewReader { proxy in
            VStack(alignment: .leading, spacing: 8) {
                yearMonthJumpMenu { requestedMonth in
                    guard let target = ProgressYearGridJumpPolicy.target(
                        for: requestedMonth,
                        availableMonths: viewModel.yearMonthAnchors,
                        calendar: viewModel.calendar
                    ) else { return }
                    withAnimation(.easeInOut(duration: 0.25)) {
                        proxy.scrollTo(target, anchor: .leading)
                    }
                }

                HStack(alignment: .top, spacing: 4) {
                    VStack(spacing: 0) {
                        Color.clear
                            .frame(width: 24, height: 44)
                            .accessibilityHidden(true)
                        ForEach(orderedWeekdays) { weekday in
                            Text(weekday.symbol)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: daySlotSize)
                                .accessibilityHidden(true)
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 0) {
                                ForEach(viewModel.yearWeeks) { week in
                                    monthHeader(for: week)
                                        .frame(width: daySlotSize, height: 44)
                                }
                            }
                            HStack(alignment: .top, spacing: 0) {
                                ForEach(viewModel.yearWeeks) { week in
                                    VStack(spacing: 0) {
                                        ForEach(week.days) { slot in
                                            daySlot(slot, showsDayNumber: false)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .defaultScrollAnchor(.trailing)
                }
            }
        }
        .accessibilityIdentifier("progress-heatmap-year-grid")
    }

    private func yearMonthJumpMenu(onSelect: @escaping (Date) -> Void) -> some View {
        Menu {
            ForEach(viewModel.yearMonthAnchors, id: \.self) { month in
                Button(viewModel.formattedMonthYear(month)) {
                    onSelect(month)
                }
            }
        } label: {
            Label("Jump to Month", systemImage: "calendar.badge.clock")
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(.rect)
        }
        .accessibilityLabel("Jump to a Year View month")
        .accessibilityHint("Moves the grid without changing or locking the selected period")
        .accessibilityIdentifier("progress-heatmap-year-month-jump")
    }

    @ViewBuilder
    private func monthHeader(for week: ProgressHeatMapWeek) -> some View {
        if let month = viewModel.monthAnchor(for: week) {
            let totals = viewModel.totals(forMonth: month)
            let selected = viewModel.isSelectedMonth(month)
            Button {
                viewModel.toggleMonth(month)
            } label: {
                Text(viewModel.formattedAbbreviatedMonth(month))
                    .font(.caption2.weight(selected ? .bold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(selected ? palette.selection.opacity(0.18) : .clear, in: .rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .id(ProgressYearGridJumpPolicy.YearMonthScrollTarget(month: month))
            .accessibilityLabel(viewModel.formattedMonthYear(month))
            .accessibilityValue("Retained activity: \(totals.reviews) reviews, \(totals.lessons) available lesson starts")
            .accessibilityHint(selected ? "Unlock this month" : "Lock this month's totals")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier(monthIdentifier(month))
        } else {
            Color.clear
                .frame(width: daySlotSize, height: 44)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func daySlot(_ slot: ProgressHeatMapDaySlot, showsDayNumber: Bool) -> some View {
        if !slot.isInPeriod {
            Color.clear
                .frame(width: daySlotSize, height: daySlotSize)
                .accessibilityHidden(true)
        } else if slot.date > viewModel.now {
            dayCell(date: slot.date, showsDayNumber: showsDayNumber, isFuture: true)
                .frame(width: daySlotSize, height: daySlotSize)
                .accessibilityHidden(true)
        } else {
            let value = viewModel.activity(on: slot.date)
            let selected = viewModel.isSelected(slot.date)
            Button {
                viewModel.toggleDay(slot.date)
            } label: {
                dayCell(date: slot.date, showsDayNumber: showsDayNumber, isFuture: false)
            }
            .buttonStyle(.plain)
            .frame(width: daySlotSize, height: daySlotSize)
            .accessibilityLabel(viewModel.formattedCompleteDate(slot.date))
            .accessibilityValue("Retained activity: \(value.reviews) reviews, \(value.lessons) available lesson starts")
            .accessibilityHint(selected ? "Unlock this day" : "Lock this day's totals")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier(dayIdentifier(slot.date))
        }
    }

    private func dayCell(date: Date, showsDayNumber: Bool, isFuture: Bool) -> some View {
        let value = viewModel.activity(on: date)
        let selected = viewModel.isSelected(date)
        return ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(isFuture ? palette.empty.opacity(0.45) : palette.color(for: value.total))
                .frame(width: daySlotSize - 14, height: daySlotSize - 14)
                .overlay {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(
                            selected ? palette.selection : Color.secondary.opacity(0.16),
                            lineWidth: selected ? 3 : 1
                        )
                }
            if showsDayNumber {
                Text(viewModel.formattedDayNumber(date))
                    .font(.caption2.monospacedDigit().weight(selected ? .bold : .regular))
                    .foregroundStyle(palette.foreground(for: value.total))
            }
        }
        .frame(width: daySlotSize, height: daySlotSize)
        .contentShape(.rect)
    }

    private var intensityLegend: some View {
        HStack(spacing: 5) {
            Text("Less activity")
            ForEach([0, 1, 4, 10, 30], id: \.self) { count in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(palette.color(for: count))
                    .frame(width: 18, height: 18)
                    .overlay {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .strokeBorder(Color.secondary.opacity(0.2))
                    }
                    .accessibilityHidden(true)
            }
            Text("More")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Activity intensity from none to high")
        .accessibilityIdentifier("progress-heatmap-legend")
    }

    private var periodSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(currentPeriodLabel)
                .font(.subheadline.weight(.semibold))
            Text("Retained activity")
                .font(.caption)
                .foregroundStyle(.secondary)
            totalsView(viewModel.periodTotals)
            if viewModel.periodTotals == .zero {
                Text("No retained activity in this period.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("progress-heatmap-period-totals")
    }

    @ViewBuilder
    private var lockedSummary: some View {
        if let selection = viewModel.selection, let totals = viewModel.selectedTotals {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(selectionLabel(selection))
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    Button("Unlock") {
                        viewModel.clearSelection()
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("progress-heatmap-unlock")
                }
                Text("Retained reviews and available lesson starts")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                totalsView(totals)
            }
            .padding(12)
            .background(palette.selection.opacity(0.12), in: .rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(palette.selection.opacity(0.6), lineWidth: 1)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(
                "\(selectionLabel(selection)). Retained activity. Reviews \(totals.reviews). Available lesson starts \(totals.lessons)."
            )
            .accessibilityIdentifier("progress-heatmap-selection")
        }
    }

    private var monthColumns: [GridItem] {
        Array(repeating: GridItem(.fixed(daySlotSize), spacing: 0), count: 7)
    }

    private var orderedWeekdays: [ProgressHeatMapWeekdayHeading] {
        let symbols = viewModel.calendar.veryShortStandaloneWeekdaySymbols
        guard !symbols.isEmpty else { return [] }
        let offset = max(0, min(symbols.count - 1, viewModel.calendar.firstWeekday - 1))
        return symbols.indices.map { position in
            let symbolIndex = (offset + position) % symbols.count
            return ProgressHeatMapWeekdayHeading(id: symbolIndex + 1, symbol: symbols[symbolIndex])
        }
    }

    private var currentPeriodLabel: String {
        switch viewModel.configuration.mode {
        case .month: monthLabel(viewModel.selectedMonth)
        case .year: yearPeriodLabel(viewModel.configuration.yearPeriod)
        }
    }

    private func monthLabel(_ date: Date) -> String {
        viewModel.formattedMonthYear(date)
    }

    private func yearPeriodLabel(_ period: ProgressHeatMapYearPeriod) -> String {
        viewModel.formattedYearPeriod(period)
    }

    private func totalsView(_ totals: ProgressHeatMapTotals) -> some View {
        Group {
            // Wrapped labels can still satisfy the horizontal ViewThatFits candidate.
            // Keep each label/value pair on its own row at accessibility sizes.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("Reviews", value: totals.reviews.formatted())
                    LabeledContent("Lessons", value: totals.lessons.formatted())
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        LabeledContent("Reviews", value: totals.reviews.formatted())
                        LabeledContent("Lessons", value: totals.lessons.formatted())
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent("Reviews", value: totals.reviews.formatted())
                        LabeledContent("Lessons", value: totals.lessons.formatted())
                    }
                }
            }
        }
        .font(.subheadline.monospacedDigit())
    }

    private func selectionLabel(_ selection: ProgressHeatMapSelection) -> String {
        switch selection {
        case .day(let date): viewModel.formattedCompleteDate(date)
        case .month(let date): monthLabel(date)
        }
    }

    private func navigationAccessibilityValue(offset: Int) -> String {
        viewModel.periodLabel(afterNavigationBy: offset) ?? "Unavailable"
    }

    private func navigationAccessibilityHint(offset: Int) -> String {
        guard let destination = viewModel.periodLabel(afterNavigationBy: offset) else {
            return "No period is available in this direction"
        }
        return "Show \(destination)"
    }

    private func dayIdentifier(_ date: Date) -> String {
        let components = viewModel.calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "progress-heatmap-day-%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    private func monthIdentifier(_ date: Date) -> String {
        let components = viewModel.calendar.dateComponents([.year, .month], from: date)
        return String(
            format: "progress-heatmap-month-%04d-%02d",
            components.year ?? 0,
            components.month ?? 0
        )
    }
}

private struct ProgressHeatMapWeekdayHeading: Identifiable {
    let id: Int
    let symbol: String
}


private struct ProgressHeatMapPalette {
    let empty: Color
    let low: Color
    let medium: Color
    let high: Color
    let veryHigh: Color
    let selection: Color
    private let theme: ProgressHeatMapTheme
    private let dark: Bool

    init(theme: ProgressHeatMapTheme, colorScheme: ColorScheme) {
        self.theme = theme
        dark = colorScheme == .dark
        switch theme {
        case .bloodAndMatcha:
            empty = Color(.tertiarySystemFill)
            low = Color(red: 0.63, green: 0.78, blue: 0.38).opacity(dark ? 0.70 : 0.55)
            medium = Color(red: 0.80, green: 0.32, blue: 0.40).opacity(0.70)
            high = Color(red: 0.72, green: 0.13, blue: 0.26).opacity(0.84)
            veryHigh = Color(red: 0.57, green: 0.06, blue: 0.18)
            selection = Color(red: 0.25, green: 0.52, blue: 0.13)
        case .pastelProphecy:
            empty = Color(.tertiarySystemFill)
            low = Color(red: 0.99, green: 0.79, blue: 0.86)
            medium = Color(red: 0.97, green: 0.58, blue: 0.71)
            high = Color(red: 0.91, green: 0.34, blue: 0.56)
            veryHigh = Color(red: 0.76, green: 0.16, blue: 0.39)
            selection = Color(red: 0.66, green: 0.10, blue: 0.32)
        case .crabCandy:
            empty = Color(.tertiarySystemFill)
            low = Color(red: 0.35, green: 0.82, blue: 0.88)
            medium = Color(red: 0.92, green: 0.48, blue: 0.70)
            high = Color(red: 0.89, green: 0.23, blue: 0.58)
            veryHigh = Color(red: 0.68, green: 0.08, blue: 0.44)
            selection = Color(red: 0.08, green: 0.57, blue: 0.66)
        case .vintageCult:
            empty = Color(.tertiarySystemFill)
            low = Color(red: 0.77, green: 0.67, blue: 0.52)
            medium = Color(red: 0.70, green: 0.46, blue: 0.52)
            high = Color(red: 0.54, green: 0.28, blue: 0.42)
            veryHigh = Color(red: 0.36, green: 0.16, blue: 0.31)
            selection = Color(red: 0.68, green: 0.43, blue: 0.24)
        }
    }

    func color(for count: Int) -> Color {
        switch count {
        case 0: empty
        case 1...3: low
        case 4...9: medium
        case 10...29: high
        default: veryHigh
        }
    }

    func foreground(for count: Int) -> Color {
        switch (theme, count) {
        case (_, 0):
            Color.primary
        case (.bloodAndMatcha, 1...3):
            Color.black
        case (.bloodAndMatcha, 4...29):
            dark ? Color.white : Color.black
        case (.bloodAndMatcha, _):
            Color.white
        case (.pastelProphecy, 1...29), (.crabCandy, 1...29):
            Color.black
        case (.pastelProphecy, _), (.crabCandy, _):
            Color.white
        case (.vintageCult, 1...9):
            Color.black
        case (.vintageCult, _):
            Color.white
        }
    }
}
