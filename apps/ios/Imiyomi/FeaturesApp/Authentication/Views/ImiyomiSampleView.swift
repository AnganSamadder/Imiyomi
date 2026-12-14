import SwiftUI
import WaniKaniCore

@MainActor
struct ImiyomiSampleView: View {
    private enum Step: Hashable {
        case lesson, pronunciation, meaning, reading, complete

        var title: String {
            switch self {
            case .lesson, .pronunciation: "Sample lesson"
            case .meaning, .reading: "Sample review"
            case .complete: "Sample"
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppAppearance private var appearance
    @Environment(\.appColorTheme) private var colorTheme
    @State private var account: SampleAccountSession?
    @State private var step = Step.lesson
    @ScaledMetric(relativeTo: .largeTitle) private var glyphSize: CGFloat = 76

    var body: some View {
        NavigationStack {
            AppScreen(title: step.title, showsHeader: false, addsScrollTail: false) {
                Text(japanese: "山")
                    .font(.system(size: glyphSize, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppTheme.spacing)
                    .background(appearance.headerGradient, in: .rect(cornerRadius: AppTheme.cardRadius))
                    .accessibilityLabel("Three upright strokes joined at the base, tallest in the middle.")

                switch step {
                case .lesson, .pronunciation:
                    lesson
                case .meaning:
                    ImiyomiSampleQuestion(kind: .meaning) { step = .reading }
                case .reading:
                    ImiyomiSampleQuestion(kind: .reading) { step = .complete }
                case .complete:
                    AppCard {
                        Label("Sample complete", systemImage: "checkmark.circle.fill")
                            .font(.title2.bold())
                            .foregroundStyle(appearance.accent)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("sample-complete")
                        Text(japanese: "You remembered both the meaning (mountain) and the reading (やま, yama).")
                    }
                    exploreAccount
                    AppPrimaryButton(title: "Reset sample") { step = .lesson }
                        .accessibilityIdentifier("sample-reset")
                }
            }
            // Each question owns its draft and feedback. Changing steps discards both.
            .id(step)
            .navigationTitle(step.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(appearance.screenBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            .toolbar {
                if step != .lesson && step != .complete {
                    SampleToolbarAction(
                        title: "Reset", placement: .topBarLeading, background: appearance.screenBackground,
                        id: "sample-reset",
                        hint: "Starts the sample lesson over"
                    ) { step = .lesson }
                }
                SampleToolbarAction(
                    title: "Done", placement: .topBarTrailing, background: appearance.screenBackground,
                    id: "sample-done",
                    hint: "Closes the sample and discards your answers"
                ) { dismiss() }
            }
        }
        .tint(appearance.accent)
        .fullScreenCover(item: $account) { session in
            SampleAccountView(session: session)
        }
    }

    private var exploreAccount: some View {
        AppCard {
            Text("Explore more of Imiyomi")
                .font(.headline)
            Text("Try Today, Reviews and Lessons with fictional data. Changes disappear when you exit.")
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                account = SampleAccountSession(colorTheme: colorTheme)
            } label: {
                Label("Explore sample account", systemImage: "rectangle.stack.person.crop")
                    .font(.headline)
                    .foregroundStyle(appearance.accent)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sample-account-open")
        }
    }

    @ViewBuilder
    private var lesson: some View {
        AppCard {
            Label("Mountain", systemImage: "mountain.2.fill")
                .font(.title2.bold())
                .foregroundStyle(appearance.accent)
                .accessibilityAddTraits(.isHeader)
            Text("Imagine a mountain range with three peaks. The tallest one is in the middle.")
            if step == .pronunciation {
                Divider()
                Text("Reading")
                    .font(.headline)
                    .foregroundStyle(appearance.accent)
                Text(japanese: "やま  ·  yama")
                    .font(.title2.bold())
                Text("Say it in two beats, ya and ma.")
            }
        }
        if step == .lesson {
            AppPrimaryButton(title: "Show reading") { step = .pronunciation }
                .accessibilityIdentifier("sample-show-reading")
        } else {
            AppPrimaryButton(title: "Start review") { step = .meaning }
                .accessibilityIdentifier("sample-start-review")
        }
        Text("Practice one word without an account. Imiyomi won’t save or send your answers.")
            .font(.footnote)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        if step == .lesson { exploreAccount }
    }
}

@MainActor
struct SampleToolbarAction: ToolbarContent {
    let title: LocalizedStringKey
    let placement: ToolbarItemPlacement
    let background: Color
    let id: String
    let hint: LocalizedStringKey
    let action: () -> Void

    var body: some ToolbarContent {
        let item = ToolbarItem(placement: placement) {
            Button(action: action) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(background.legibleForeground)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(background)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(id)
            .accessibilityHint(hint)
        }
        if #available(iOS 26.0, *) {
            item.sharedBackgroundVisibility(.hidden)
        } else {
            item
        }
    }
}

@MainActor
private struct ImiyomiSampleQuestion: View {
    // This value only goes to the pure answer checker, never to a study session.
    private static let mountain = SubjectSnapshot(
        id: -1, object: "vocabulary", characters: "山", slug: "山", level: 1,
        meanings: [MeaningSnapshot(meaning: "mountain", primary: true, acceptedAnswer: true)],
        readings: [ReadingSnapshot(reading: "やま", primary: true, acceptedAnswer: true)]
    )

    @AppAppearance private var appearance
    let kind: AnswerChecker.QuestionKind
    let onCorrect: () -> Void
    @State private var draft = ""
    @State private var needsRetry = false
    @AccessibilityFocusState private var retryFocused: Bool
    @FocusState private var editing: Bool
    @Environment(\.colorScheme) private var colorScheme

    private var isMeaning: Bool { kind == .meaning }
    private var isEmpty: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        AppCard {
            if !isMeaning {
                Label("Meaning correct", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(AppTheme.successText(for: colorScheme))
            }
            Text(isMeaning ? "Meaning · 1 of 2" : "Reading · 2 of 2")
                .font(.headline)
                .foregroundStyle(appearance.accent)
                .accessibilityAddTraits(.isHeader)
            Text(isMeaning ? "What does this word mean?" : "How do you read this word?")
            if needsRetry {
                Text(japanese: isMeaning ? "Try again. Think of a mountain." : "Try again. Type やま or yama.")
                    .font(.body.weight(.semibold))
                    .accessibilityFocused($retryFocused)
                    .accessibilityIdentifier("sample-retry")
            }
            TextField(isMeaning ? "English meaning" : "Kana or romaji", text: $draft)
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .frame(minHeight: 44)
                .accessibilityLabel(isMeaning ? "English meaning" : "Reading in kana or romaji")
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($editing)
                .submitLabel(.go)
                .onSubmit(check)
                .accessibilityIdentifier(isMeaning ? "sample-meaning" : "sample-reading")
        }
        AppPrimaryButton(title: "Check answer", action: check)
            .disabled(isEmpty)
            .opacity(isEmpty ? 0.5 : 1)
            .accessibilityIdentifier("sample-check")
    }

    private func check() {
        guard !isEmpty else { return }
        editing = false
        if AnswerChecker.evaluate(draft, for: Self.mountain, questionKind: kind).isCorrect {
            onCorrect()
        } else {
            draft = ""
            needsRetry = true
            retryFocused = true
        }
    }
}
