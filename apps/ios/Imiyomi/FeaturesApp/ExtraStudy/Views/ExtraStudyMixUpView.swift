import SwiftUI
import WaniKaniCore

struct ExtraStudyMixUpButton: View {
    let query: ExtraStudyMixUp
    let viewModel: ExtraStudyViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var presented = false

    var body: some View {
        Button {
            presented = true
        } label: {
            Label("Check for a Mix-Up", systemImage: "arrow.left.arrow.right")
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(.primary)
        }
        .appSecondaryButtonStyle()
        .accessibilityHint("Find a learned item that matches your answer and practice the pair.")
        .accessibilityIdentifier("extra-study-mix-up")
        .sheet(isPresented: $presented) {
            MixUpSheet(query: query, mistakeID: viewModel.mixUpHistory.mistakeID, viewModel: viewModel)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { presented = false }
        }
        .onChange(of: query) { presented = false }
    }
}

private struct MixUpSheet: View {
    let query: ExtraStudyMixUp
    let mistakeID: UUID
    @ObservedObject var viewModel: ExtraStudyViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var result: ExtraStudyMixUp.Result?
    @State private var failed = false
    @State private var attempt = 0
    @State private var quiz: ExtraStudyMixUp.Quiz?

    var body: some View {
        NavigationStack {
            Group {
                if let quiz {
                    MixUpPractice(initialQuiz: quiz, reset: { self.quiz = nil })
                } else {
                    AppScreen(title: "Mix-Up", showsHeader: false) {
                        comparison
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .navigationTitle(quiz == nil ? "Check for a Mix-Up" : "Practice Pair")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .tint(Color.primary)
                        .accessibilityIdentifier("mix-up-done")
                }
            }
        }
        .task(id: attempt) {
            do {
                guard mistakeID == viewModel.mixUpHistory.mistakeID else {
                    dismiss()
                    return
                }
                result = try await viewModel.findMixUp(query)
            } catch is CancellationError {
                if !Task.isCancelled { dismiss() }
            } catch {
                failed = true
            }
        }
    }

    @ViewBuilder
    private var comparison: some View {
        if failed {
            Text("Couldn’t check learned items on this device. Your answer is still in Extra Study.")
            AppPrimaryButton(title: "Try Again") {
                failed = false
                attempt += 1
            }
        } else if let result {
            if query.kind == .meaning {
                Text("Mix-ups use WaniKani meanings only. Personal synonyms are excluded.")
                    .font(.subheadline)
            }
            switch result {
            case .noMatch:
                ContentUnavailableView(
                    "No Exact Match", systemImage: "magnifyingglass",
                    description: Text("No other learned item with characters matched this \(side) on your device.")
                )
                .accessibilityIdentifier("mix-up-no-match")
            case .belongsToPrompt:
                Text("This answer may belong to the original item. Your Extra Study result stays the same.")
            case let .matches(prompt, alternatives):
                let original = ExtraStudySubjectPresentation(subject: prompt.subject)
                Text("Closing this sheet clears the quiz. Your Extra Study progress stays the same.")
                    .font(.subheadline)
                AppCard {
                    item(prompt, info: original, title: "Original \(side)")
                }
                if alternatives.count > 1 {
                    Text("Several items match. Pick the one you had in mind.")
                        .font(.headline)
                }
                ForEach(viewModel.mixUpHistory.ranked(alternatives, for: query)) { match in
                    let alternative = ExtraStudySubjectPresentation(subject: match.subject)
                    let count = viewModel.mixUpHistory.count(query, matchID: match.id)
                    let repeatLabel = count > 1 ? "\(count) confirmed mix-ups this session" : ""
                    AppCard {
                        if count > 1 {
                            Label(repeatLabel, systemImage: "repeat")
                                .font(.subheadline.weight(.semibold))
                                .accessibilityLabel(repeatLabel)
                                .accessibilityIdentifier("mix-up-repeat-\(match.id)")
                        }
                        item(match, info: alternative, title: "Matches your \(side)")
                        AppPrimaryButton(title: "Quiz Me on This Pair") {
                            guard viewModel.selectMixUp(match, for: query, mistakeID: mistakeID) else {
                                dismiss()
                                return
                            }
                            quiz = ExtraStudyMixUp.Quiz(prompt: prompt, match: match, query: query)
                        }
                        .accessibilityLabel("Quiz Me on This Pair, \(alternative.mixUpIdentity) and \(original.mixUpIdentity)")
                        .accessibilityValue(repeatLabel)
                        .accessibilityIdentifier("mix-up-practice-\(match.id)")
                    }
                }
            }
        } else {
            ProgressView("Checking learned items…")
                .frame(maxWidth: .infinity)
        }
    }

    private var side: String { query.kind == .meaning ? "meaning" : "reading" }

    private func item(_ item: ExtraStudyMixUp.Item, info: ExtraStudySubjectPresentation, title: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(japanese: info.displayName).font(.largeTitle.bold())
            Text(japanese: item.answer).font(.title3.weight(.semibold))
            Text("\(info.subjectTypeLabel) • \(info.levelText)").font(.caption)
            if query.kind == .reading || item.answer != info.primaryMeaning {
                Text(info.primaryMeaning)
            }
            if query.kind == .meaning, let reading = info.primaryReading {
                Text(japanese: reading.text)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("mix-up-item-\(item.id)")
    }
}

private extension ExtraStudySubjectPresentation {
    var mixUpIdentity: String { "\(subjectTypeLabel) \(displayName)" }
}

private struct MixUpPractice: View {
    @State private var quiz: ExtraStudyMixUp.Quiz
    @State private var answer = ""
    @FocusState private var focused: Bool
    @AccessibilityFocusState private var announceFeedback: Bool
    let reset: () -> Void

    init(initialQuiz: ExtraStudyMixUp.Quiz, reset: @escaping () -> Void) {
        _quiz = State(initialValue: initialQuiz)
        self.reset = reset
    }

    var body: some View {
        AppScreen(title: "Practice Pair", showsHeader: false) {
            if quiz.completed == 2 {
                Label("Both items correct", systemImage: "checkmark.circle.fill")
                    .font(.title2.bold())
                    .accessibilityIdentifier("mix-up-complete")
                    .accessibilityFocused($announceFeedback)
                    .onAppear { announceFeedback = true }
                Text("Close this quiz to return to your Extra Study question.")
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                AppCard {
                    let info = ExtraStudySubjectPresentation(subject: quiz.current.subject)
                    prompt(info)
                    if let feedback = quiz.feedback {
                        Text(japanese: "Your answer: \(feedback.submittedAnswer)")
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("mix-up-submitted-answer")
                        let correct = feedback.isCorrect
                        let message = feedback.guidance?.message
                            ?? (correct ? "Correct" : "Try again. Expected \(quiz.current.answer).")
                        Label(message, systemImage: correct ? "checkmark.circle.fill" : "arrow.clockwise")
                            .accessibilityIdentifier(correct ? "mix-up-correct" : "mix-up-retry")
                            .accessibilityFocused($announceFeedback)
                            .onAppear { announceFeedback = true }
                        let retryTitle = feedback.keepsDraft ? "Edit Answer" : "Try Again"
                        AppPrimaryButton(title: correct ? (quiz.completed == 0 ? "Next Item" : "Finish") : retryTitle) {
                            if !feedback.keepsDraft { answer = "" }
                            quiz.advance()
                        }
                        .accessibilityIdentifier("mix-up-advance")
                    } else {
                        RomajiTextField(
                            text: $answer, placeholder: quiz.kind == .reading ? "Reading" : "Meaning",
                            targetScript: script, onSubmit: submit, onDismiss: { focused = false }
                        )
                        .frame(minHeight: 44)
                        .focused($focused)
                        .accessibilityLabel("\(side) for \(info.mixUpIdentity)")
                        .accessibilityIdentifier("mix-up-answer")
                        .onAppear { focused = true }
                        AppEntrySubmitButton(title: "Check Answer", action: submit)
                            .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("mix-up-check")
                    }
                }
            }
            Button(quiz.completed == 2 ? "Compare Again" : "Reset Quiz", action: reset)
                .frame(minHeight: 44)
                .accessibilityIdentifier("mix-up-reset")
        }
    }

    private var side: String {
        if quiz.kind == .reading { return "Reading" }
        return quiz.requiresExactSpelling ? "Meaning • Exact spelling" : "Meaning"
    }

    private func prompt(_ info: ExtraStudySubjectPresentation) -> some View {
        VStack(alignment: .leading) {
            Text("\(side) • \(quiz.completed + 1) of 2").font(.headline)
            Text(japanese: info.displayName).font(.largeTitle.bold())
            Text(info.subjectTypeLabel).font(.subheadline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("mix-up-prompt")
    }

    private var script: RomajiKanaConverter.KanaScript? {
        guard quiz.kind == .reading else { return nil }
        return ExtraStudyGrade.readingScript(for: quiz.current.subject)
    }

    private func submit() {
        quiz.submit(answer)
        if quiz.feedback != nil { focused = false }
    }
}
