import SwiftUI
import WaniKaniCore

struct StudyReminderChoicesView: View {
    let saved: StudyReminderConfiguration
    let disabled: Bool
    let apply: (StudyReminderConfiguration) async -> Void

    @State private var lessonMinute: Int
    @State private var reviewEnabled: Bool
    @State private var quietEnabled: Bool
    @State private var quietStart: Int
    @State private var quietEnd: Int
    @State private var minimumEnabled: Bool
    @State private var minimumText: String
    @State private var validationMessage: String?
    @FocusState private var minimumFocused: Bool

    init(configuration: StudyReminderConfiguration, saved: StudyReminderConfiguration, disabled: Bool,
         apply: @escaping (StudyReminderConfiguration) async -> Void) {
        self.saved = saved
        self.disabled = disabled
        self.apply = apply
        _lessonMinute = State(initialValue: configuration.lessonMinuteOfDay)
        _reviewEnabled = State(initialValue: configuration.reviewEnabled)
        _quietEnabled = State(initialValue: configuration.quietHoursEnabled)
        _quietStart = State(initialValue: configuration.quietStartMinuteOfDay)
        _quietEnd = State(initialValue: configuration.quietEndMinuteOfDay)
        _minimumEnabled = State(initialValue: configuration.minimumReviewCount != nil)
        _minimumText = State(initialValue: configuration.minimumReviewCount.map(String.init) ?? "10")
    }

    var body: some View {
        AppCard {
            VStack(alignment: .leading, spacing: 14) {
                Text("Saved choices").font(.headline)
                Text(savedSummary)
                    .font(.caption)
                    .accessibilityIdentifier("settings-reminder-saved-choices")
                Text("Edits take effect after Apply succeeds. Leaving this page discards unapplied edits.")
                    .font(.caption).foregroundStyle(.secondary)
                Divider()
                editor
                    .disabled(disabled)
                Text("When lessons are available, their reminder is planned for tomorrow. "
                    + "Review alerts use the next eligible future hourly forecast; "
                    + "later refreshes can plan another alert. Quiet hours defer either alert "
                    + "until the window ends. Times follow your local calendar when the app next checks them.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .toolbar {
            if minimumFocused {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { minimumFocused = false }
                }
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 14) {
            clock("Lesson time", minute: $lessonMinute, id: "lesson-time")
            Toggle("Review alerts", isOn: $reviewEnabled)
                .accessibilityIdentifier("settings-reminder-reviews")
            Toggle("Minimum review count", isOn: $minimumEnabled)
                .disabled(!reviewEnabled)
                .accessibilityIdentifier("settings-reminder-minimum-enabled")
            if minimumEnabled {
                TextField("Minimum reviews (1–10000)", text: $minimumText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .focused($minimumFocused)
                    .disabled(!reviewEnabled)
                    .accessibilityIdentifier("settings-reminder-minimum-count")
            }
            Toggle("Quiet hours", isOn: $quietEnabled)
                .accessibilityIdentifier("settings-reminder-quiet-hours")
            if quietEnabled {
                clock("Quiet hours start", minute: $quietStart, id: "quiet-start")
                clock("Quiet hours end", minute: $quietEnd, id: "quiet-end")
                Text("An end earlier than the start continues into the next day. Start and end must differ.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let validationMessage {
                Text(validationMessage).foregroundStyle(.red)
                    .accessibilityIdentifier("settings-reminder-choice-error")
            }
            Button("Apply reminder choices") { applyDraft() }
                .accessibilityIdentifier("settings-reminder-apply")
        }
    }

    private func applyDraft() {
        let minimum = minimumEnabled ? Int(minimumText) : nil
        guard !minimumEnabled || minimum.map({ (1...10_000).contains($0) }) == true else {
            validationMessage = "Enter a whole minimum count from 1 to 10000."
            return
        }
        let configuration = StudyReminderConfiguration(lessonMinuteOfDay: lessonMinute, reviewEnabled: reviewEnabled,
            quietHoursEnabled: quietEnabled, quietStartMinuteOfDay: quietStart,
            quietEndMinuteOfDay: quietEnd, minimumReviewCount: minimum)
        do { try configuration.validate() } catch {
            validationMessage = "Choose different quiet-hour start and end times."
            return
        }
        validationMessage = nil
        minimumFocused = false
        Task { await apply(configuration) }
    }

    private var savedSummary: String {
        let lessons = Self.time(saved.lessonMinuteOfDay).formatted(date: .omitted, time: .shortened)
        let reviews = saved.reviewEnabled ? "Review alerts on" : "Review alerts off"
        let minimum = saved.minimumReviewCount.map { "Minimum \($0) reviews" } ?? "No minimum review count"
        let quiet: String
        if saved.quietHoursEnabled {
            let start = Self.time(saved.quietStartMinuteOfDay).formatted(date: .omitted, time: .shortened)
            let end = Self.time(saved.quietEndMinuteOfDay).formatted(date: .omitted, time: .shortened)
            quiet = "Quiet hours \(start)–\(end)"
        } else { quiet = "Quiet hours off" }
        return "Lessons \(lessons) · \(reviews) · \(minimum) · \(quiet)"
    }

    private func clock(_ title: String, minute: Binding<Int>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            DatePicker(title, selection: Binding(
                get: { Self.time(minute.wrappedValue) },
                set: {
                    let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                    minute.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                }
            ), displayedComponents: .hourAndMinute)
            .labelsHidden()
            .accessibilityLabel(title)
            .accessibilityIdentifier("settings-reminder-\(id)")
        }
    }

    private static func time(_ minute: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2001, month: 1, day: 15,
            hour: minute / 60, minute: minute % 60)) ?? .now
    }
}
