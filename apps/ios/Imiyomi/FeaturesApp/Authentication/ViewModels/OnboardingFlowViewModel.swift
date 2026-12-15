import Combine
import Foundation

enum OnboardingStep: String, CaseIterable, Sendable {
    case learningLoop = "learning-loop"
    case memorySystem = "memory-system"
    case connectAccount = "connect-account"
}

enum OnboardingFirstLaunchOutcome: String, Codable, Equatable, Sendable {
    case completed
    case skipped
}

enum OnboardingEntryPoint: Equatable, Sendable {
    case firstLaunch
    case settings
}

enum OnboardingFlowExit: Equatable, Sendable {
    case completed
    case skipped
    case dismissed
}

struct OnboardingProgressSnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var firstLaunchStepID: String?
    var settingsStepID: String?
    var firstLaunchOutcome: OnboardingFirstLaunchOutcome?

    init(
        version: Int = currentVersion,
        firstLaunchStepID: String? = nil,
        settingsStepID: String? = nil,
        firstLaunchOutcome: OnboardingFirstLaunchOutcome? = nil
    ) {
        self.version = version
        self.firstLaunchStepID = firstLaunchStepID
        self.settingsStepID = settingsStepID
        self.firstLaunchOutcome = firstLaunchOutcome
    }

    static let fresh = OnboardingProgressSnapshot()
}

@MainActor
protocol OnboardingProgressStoring: AnyObject {
    func loadSnapshot() -> OnboardingProgressSnapshot?
    func saveSnapshot(_ snapshot: OnboardingProgressSnapshot)
}

/// An isolated store for previews, tests, and hermetic fixture roots.
/// Each instance owns its state and has no production persistence or network dependency.
@MainActor
final class InMemoryOnboardingProgressStore: OnboardingProgressStoring {
    private(set) var snapshot: OnboardingProgressSnapshot?

    init(snapshot: OnboardingProgressSnapshot? = nil) {
        self.snapshot = snapshot
    }

    func loadSnapshot() -> OnboardingProgressSnapshot? {
        snapshot
    }

    func saveSnapshot(_ snapshot: OnboardingProgressSnapshot) {
        self.snapshot = snapshot
    }
}

/// Account-independent production persistence for the local onboarding guide.
/// This store contains only versioned step identifiers and completion state.
@MainActor
final class UserDefaultsOnboardingProgressStore: OnboardingProgressStoring {
    private static let key = "nativeOnboardingProgress"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(
        defaults: UserDefaults,
        encoder: JSONEncoder = JSONEncoder(),
        decoder: JSONDecoder = JSONDecoder()
    ) {
        self.defaults = defaults
        self.encoder = encoder
        self.decoder = decoder
    }

    func loadSnapshot() -> OnboardingProgressSnapshot? {
        guard let data = defaults.data(forKey: Self.key) else { return nil }
        return try? decoder.decode(OnboardingProgressSnapshot.self, from: data)
    }

    func saveSnapshot(_ snapshot: OnboardingProgressSnapshot) {
        guard let data = try? encoder.encode(snapshot) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

@MainActor
final class OnboardingFlowViewModel: ObservableObject {
    @Published private(set) var currentStep: OnboardingStep

    let entryPoint: OnboardingEntryPoint

    private let progressStore: OnboardingProgressStoring
    private var snapshot: OnboardingProgressSnapshot

    init(entryPoint: OnboardingEntryPoint, progressStore: OnboardingProgressStoring) {
        self.entryPoint = entryPoint
        self.progressStore = progressStore

        let restoration = Self.restore(progressStore.loadSnapshot())
        snapshot = restoration.snapshot
        currentStep = Self.restoredStep(for: entryPoint, from: restoration.snapshot)

        if restoration.didRepair {
            progressStore.saveSnapshot(restoration.snapshot)
        }
    }

    var stepPosition: Int {
        guard let index = OnboardingStep.allCases.firstIndex(of: currentStep) else {
            return 1
        }
        return index + 1
    }

    var stepCount: Int {
        OnboardingStep.allCases.count
    }

    var canGoBack: Bool {
        stepPosition > 1
    }

    var canSkip: Bool {
        entryPoint == .firstLaunch
            && snapshot.firstLaunchOutcome == nil
            && currentStep != .connectAccount
    }

    var primaryActionTitle: String {
        currentStep == .connectAccount ? "Done" : "Continue"
    }

    @discardableResult
    func performPrimaryAction() -> OnboardingFlowExit? {
        guard currentStep == .connectAccount else {
            move(to: OnboardingStep.allCases[stepPosition])
            return nil
        }

        return done()
    }

    func goBack() {
        guard canGoBack else { return }
        move(to: OnboardingStep.allCases[stepPosition - 2])
    }

    @discardableResult
    func skip() -> OnboardingFlowExit? {
        guard canSkip else { return nil }
        snapshot.firstLaunchOutcome = .skipped
        persist()
        return .skipped
    }

    /// Reveals the root's token form without recording guide completion.
    /// Settings is reference-only; the final guide step already exits through Done.
    @discardableResult
    func connectAccount() -> OnboardingFlowExit? {
        skip()
    }

    @discardableResult
    func done() -> OnboardingFlowExit {
        switch entryPoint {
        case .firstLaunch:
            snapshot.firstLaunchStepID = OnboardingStep.connectAccount.rawValue
            snapshot.firstLaunchOutcome = .completed
            persist()
            return .completed
        case .settings:
            snapshot.settingsStepID = nil
            persist()
            return .dismissed
        }
    }

    private func move(to step: OnboardingStep) {
        currentStep = step
        switch entryPoint {
        case .firstLaunch:
            snapshot.firstLaunchStepID = step.rawValue
        case .settings:
            snapshot.settingsStepID = step.rawValue
        }
        persist()
    }

    private func persist() {
        progressStore.saveSnapshot(snapshot)
    }

    private static func restoredStep(
        for entryPoint: OnboardingEntryPoint,
        from snapshot: OnboardingProgressSnapshot
    ) -> OnboardingStep {
        let stepID: String?
        switch entryPoint {
        case .firstLaunch:
            stepID = snapshot.firstLaunchStepID
        case .settings:
            stepID = snapshot.settingsStepID
        }
        return stepID.flatMap(OnboardingStep.init(rawValue:)) ?? .learningLoop
    }

    private static func restore(
        _ storedSnapshot: OnboardingProgressSnapshot?
    ) -> (snapshot: OnboardingProgressSnapshot, didRepair: Bool) {
        guard var snapshot = storedSnapshot else {
            return (.fresh, false)
        }

        guard snapshot.version == OnboardingProgressSnapshot.currentVersion else {
            return (.fresh, true)
        }

        var didRepair = false
        if let stepID = snapshot.firstLaunchStepID,
           OnboardingStep(rawValue: stepID) == nil {
            snapshot.firstLaunchStepID = nil
            didRepair = true
        }
        if let stepID = snapshot.settingsStepID,
           OnboardingStep(rawValue: stepID) == nil {
            snapshot.settingsStepID = nil
            didRepair = true
        }

        return (snapshot, didRepair)
    }
}
