import SwiftUI
import WaniKaniCore

struct CriticalItemsPracticeButton: View {
    let viewModel: ProgressOverviewViewModel
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Label("Practice Critical Items", systemImage: "play.fill")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .appProminentButtonStyle()
        .accessibilityHint("Practice missed meanings and readings on this device.")
        .sheet(isPresented: $isPresented) {
            CriticalItemsPracticeView(viewModel: viewModel)
        }
    }
}

private struct CriticalItemsPracticeView: View {
    @ObservedObject var viewModel: ProgressOverviewViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @AppAppearance private var appearance
    @FocusState private var focused: Bool
    @AccessibilityFocusState private var feedbackFocused: Bool
    @State private var quiz = CriticalItemsPractice(items: [], maximumLevel: 0)
    @State private var includeSingleMisses = false
    @State private var changed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                AppCard {
                    if quiz.candidates.isEmpty {
                        Text("No questions available").font(.headline)
                        Text("Only items you’ve studied with a saved character and answer can be practiced here. Refresh Progress to check again.")
                    } else if quiz.questions.isEmpty {
                        setup
                    } else if let question = quiz.current {
                        prompt(question)
                    } else {
                        completion
                    }
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(appearance.screenBackground)
            .navigationTitle("Critical Items")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(quiz.current == nil ? "Done" : "End Practice") { dismiss() }
                }
            }
        }
        .tint(appearance.accent)
        .onChange(of: viewModel.snapshot?.criticalItems, initial: true) {
            updateQuestions()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { updateQuestions() }
        }
    }

    private func updateQuestions() {
        let updated = viewModel.makeCriticalItemsPractice()
        guard quiz.candidates != updated.candidates else { return }
        changed = !quiz.questions.isEmpty
        quiz = updated
    }

    private var setup: some View {
        let count = quiz.eligible(includeSingleMisses: includeSingleMisses).count
        let size = min(count, CriticalItemsPractice.roundSize)
        return Group {
            if changed {
                Label("Your available items changed. Start a new round.", systemImage: "arrow.clockwise")
            }
            Text("Practice missed answers").font(.title2.bold())
            Text("These items are below 75% correct in reviews. Start with the lowest scores.")
            if viewModel.isSnapshotStale {
                Label("Using the last loaded review statistics.", systemImage: "clock")
            }
            if quiz.hasRepeatedMisses {
                Text("Practice meanings and readings you’ve missed at least twice.")
                if quiz.candidates.contains(where: { $0.misses == 1 }) {
                    Toggle("Include single misses", isOn: $includeSingleMisses)
                }
            } else {
                Text("Each available question was missed once.")
            }
            Text("Closing this quiz clears your answers. Your review schedule, statistics and saved Extra Study stay the same.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            if count > size {
                Text("\(count) questions in rounds of \(size)").font(.subheadline)
            }
            AppPrimaryButton(title: size == 1 ? "Start 1 Question" : "Start \(size) Questions") {
                guard checkAccess() else { return }
                quiz.start(includeSingleMisses: includeSingleMisses)
            }
            .accessibilityIdentifier("critical-practice-start")
        }
    }

    @ViewBuilder
    private func prompt(_ question: CriticalItemsPractice.Question) -> some View {
        let kind = question.kind == .meaning ? "Meaning" : "Reading"
        Text("Question \(quiz.index + 1) of \(quiz.questions.count)")
            .font(.subheadline.weight(.semibold))
        Text(japanese: question.subject.characters ?? "")
            .font(.largeTitle.bold())
            .frame(maxWidth: .infinity, minHeight: 72)
            .padding(.vertical, 6)
            .foregroundStyle(WKColor.forSubjectType(question.subject.object).legibleForeground)
            .background(WKColor.forSubjectType(question.subject.object), in: .rect(cornerRadius: 12))
        Text(kind).font(.headline)
        let misses = question.misses == 1 ? "1 miss" : "\(question.misses) misses"
        Text("\(question.percentage)% correct overall · \(misses) on \(kind.lowercased())")
            .font(.subheadline)
            .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
        if quiz.feedback == .none {
            RomajiTextField(
                text: $quiz.answer, placeholder: "Type the \(kind.lowercased())",
                targetScript: question.script, onSubmit: submit, onDismiss: { focused = false }
            )
            .focused($focused)
            .frame(minHeight: 44)
            .padding(.horizontal, 12)
            .background(Color(.tertiarySystemBackground), in: .rect(cornerRadius: 10))
            .accessibilityLabel(Text(japanese: "\(kind) for \(question.subject.characters ?? "")"))
            .accessibilityIdentifier("critical-practice-answer")
            .onAppear { focused = true }
            AppPrimaryButton(title: "Submit Answer", action: submit)
                .disabled(quiz.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } else {
            Text(japanese: "Your answer: \(quiz.answer)")
            feedback
                .accessibilityFocused($feedbackFocused)
                .onAppear { feedbackFocused = true }
            AppPrimaryButton(title: advanceTitle) {
                guard checkAccess() else { return }
                quiz.advance()
            }
            .accessibilityIdentifier("critical-practice-next")
        }
    }

    private func checkAccess() -> Bool {
        let maximum = viewModel.criticalPracticeMaximumLevel()
        guard quiz.candidates.allSatisfy({ $0.subject.level <= maximum }) else {
            updateQuestions()
            return false
        }
        return true
    }

    private func submit() {
        guard checkAccess() else { return }
        quiz.submit()
        if quiz.feedback != .none { focused = false }
    }

    @ViewBuilder
    private var feedback: some View {
        switch quiz.feedback {
        case .none: EmptyView()
        case .correct:
            Label("Correct", systemImage: "checkmark.circle.fill")
                .foregroundStyle(AppTheme.successText(for: colorScheme))
        case .incorrect(let expected):
            Label("Incorrect. Expected \(expected)", systemImage: "xmark.circle.fill")
        case .guidance(let guidance):
            Label(guidance.message, systemImage: "exclamationmark.bubble.fill")
        }
    }

    private var advanceTitle: String {
        guard quiz.feedback == .correct else { return "Try Again" }
        return quiz.index + 1 == quiz.questions.count ? "Finish" : "Continue"
    }

    @ViewBuilder
    private var completion: some View {
        Label(quiz.remaining.isEmpty ? "Practice complete" : "Round complete", systemImage: "checkmark.seal.fill")
            .font(.title2.bold())
            .foregroundStyle(AppTheme.successText(for: colorScheme))
        Text(quiz.questions.count == 1 ? "You answered 1 question." : "You answered \(quiz.questions.count) questions.")
        Text("Your review schedule is unchanged.").font(.subheadline)
        if !quiz.remaining.isEmpty {
            AppPrimaryButton(title: "Next Round") {
                guard checkAccess() else { return }
                quiz.nextRound()
            }
            Button("Back to Progress") { dismiss() }
                .appSecondaryButtonStyle()
                .controlSize(.large)
        } else {
            AppPrimaryButton(title: "Back to Progress") { dismiss() }
                .accessibilityIdentifier("critical-practice-done")
        }
    }
}
