/// Invalid explicit account-profile selection at the hermetic launch boundary.
///
/// Errors deliberately omit argument values: a misplaced credential or another
/// sensitive launch argument must not appear in failure diagnostics.
public enum HermeticFixtureAccountScenarioSelectorError: Error, Equatable, Sendable {
    /// The selector has no value, an empty value, or another flag in place of its value.
    case missingValue
    /// The value does not name a supported account profile.
    case unknownValue
    /// Even identical repetitions are ambiguous launch configuration.
    case repeatedSelector
}

/// Validates explicit account selection without constructing any runtime dependencies.
public enum HermeticFixtureAccountScenarioSelector {
    /// Returns the explicitly selected profile, or `nil` only when the flag is absent.
    ///
    /// Root composition may apply its existing default or legacy probe mapping only
    /// for `nil`. A thrown error must stop launch before any dependency graph is built;
    /// it must never be converted to a default profile or a production runtime.
    public static func resolveExplicit(arguments: [String]) throws -> HermeticFixtureScenario? {
        let selectorIndices = arguments.indices.filter {
            arguments[$0] == "-FixtureAccountScenario"
        }
        guard selectorIndices.count <= 1 else {
            throw HermeticFixtureAccountScenarioSelectorError.repeatedSelector
        }
        guard let index = selectorIndices.first else { return nil }
        guard arguments.indices.contains(index + 1),
              !arguments[index + 1].isEmpty,
              !arguments[index + 1].hasPrefix("-") else {
            throw HermeticFixtureAccountScenarioSelectorError.missingValue
        }
        guard let scenario = HermeticFixtureScenario(rawValue: arguments[index + 1]) else {
            throw HermeticFixtureAccountScenarioSelectorError.unknownValue
        }
        return scenario
    }
}
