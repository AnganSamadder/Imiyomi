import Foundation
import WaniKaniCore

enum FixtureScriptLaunchSelectionError: Error, Equatable, Sendable {
    case duplicateSelectorFlag
    case missingSelectorIdentifier
    case unknownSelectorIdentifier
}

/// One closed-catalog script selected before fixture-root composition.
struct FixtureScriptLaunchSelection: Equatable, Sendable {
    static let argument = "-FixtureScriptState"

    let identifier: String
    let selector: HermeticFixtureScriptSelector?
    let reviewLifecycleScript: HermeticFixtureReviewLifecycleScript?

    init(identifier: String, selector: HermeticFixtureScriptSelector) {
        self.identifier = identifier
        self.selector = selector
        reviewLifecycleScript = nil
    }

    init(identifier: String, reviewLifecycleScript: HermeticFixtureReviewLifecycleScript) {
        self.identifier = identifier
        selector = nil
        self.reviewLifecycleScript = reviewLifecycleScript
    }

    static func resolve(
        arguments: [String],
        catalog: HermeticFixtureScriptCatalog = .wave85Foundation
    ) throws -> FixtureScriptLaunchSelection? {
        let flagIndices = arguments.indices.filter { arguments[$0] == argument }
        guard flagIndices.count <= 1 else {
            throw FixtureScriptLaunchSelectionError.duplicateSelectorFlag
        }
        guard let flagIndex = flagIndices.first else { return nil }
        let valueIndex = arguments.index(after: flagIndex)
        guard arguments.indices.contains(valueIndex),
              !arguments[valueIndex].hasPrefix("-") else {
            throw FixtureScriptLaunchSelectionError.missingSelectorIdentifier
        }

        let identifier = arguments[valueIndex]
        let stateMatches = catalog.allStateKeys.filter { $0.storageIdentifier == identifier }
        let lifecycleMatches = catalog.reviewLifecycleScripts.filter {
            lifecycleIdentifier(for: $0) == identifier
        }
        guard stateMatches.count + lifecycleMatches.count == 1 else {
            // An invalid launch value may be a credential pasted into the wrong
            // field. Fail closed without retaining it in a crash-log-visible error.
            throw FixtureScriptLaunchSelectionError.unknownSelectorIdentifier
        }
        if let key = stateMatches.first {
            return FixtureScriptLaunchSelection(
                identifier: identifier,
                selector: selector(for: key)
            )
        }
        guard let script = lifecycleMatches.first else {
            throw FixtureScriptLaunchSelectionError.unknownSelectorIdentifier
        }
        return FixtureScriptLaunchSelection(
            identifier: identifier,
            reviewLifecycleScript: script
        )
    }

    static func lifecycleIdentifier(
        for script: HermeticFixtureReviewLifecycleScript
    ) -> String {
        "review-lifecycle.\(script.rawValue)"
    }

    private static func selector(
        for key: HermeticFixtureScriptStateKey
    ) -> HermeticFixtureScriptSelector {
        switch key {
        case .read(let surface, let script):
            .read(surface: surface, script: script)
        case .validation(let surface, let script):
            .validation(surface: surface, script: script)
        case .notification(let script):
            .notification(script)
        case .sessionStore(let script):
            .sessionStore(script)
        case .genericMutation(let script):
            .genericMutation(script)
        case .reviewRecovery(let script):
            .reviewRecovery(script)
        case .lessonInitialSession(let script):
            .lessonInitialSession(script)
        case .lessonQueueRead(let script):
            .lessonQueueRead(script)
        }
    }
}
