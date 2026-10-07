import Testing
@testable import WaniKaniCore

struct HermeticFixtureAccountScenarioSelectorTests {
    @Test(arguments: HermeticFixtureScenario.allCases)
    func validExplicitScenarioIsPreserved(_ scenario: HermeticFixtureScenario) throws {
        let result = try HermeticFixtureAccountScenarioSelector.resolveExplicit(
            arguments: ["WaniKani", "-FixtureAccountScenario", scenario.rawValue]
        )

        #expect(result == scenario)
    }

    @Test
    func absentSelectorLeavesDefaultAndLegacyResolutionToRoot() throws {
        for arguments in [
            ["WaniKani"],
            ["-FixtureAccount", "-FixtureReviewSingleRadical"],
            ["-UITesting", "-UITestScenario", "reviewSmallKana"]
        ] {
            #expect(try HermeticFixtureAccountScenarioSelector.resolveExplicit(
                arguments: arguments
            ) == nil)
        }
    }

    @Test
    func explicitScenarioWinsWithoutConsumingLegacyProbeArguments() throws {
        #expect(try HermeticFixtureAccountScenarioSelector.resolveExplicit(arguments: [
            "-UITestScenario", "reviewSmallKana",
            "-FixtureAccountScenario", "newUser",
            "-FixtureReviewSingleRadical"
        ]) == .newUser)
    }

    @Test
    func missingValueRejectsEndOfArgumentsEmptyValueAndNextFlag() {
        for arguments in [
            ["-FixtureAccountScenario"],
            ["-FixtureAccountScenario", ""],
            ["-FixtureAccountScenario", "-FixtureAccountAuthenticated"]
        ] {
            #expect(throws: HermeticFixtureAccountScenarioSelectorError.missingValue) {
                try HermeticFixtureAccountScenarioSelector.resolveExplicit(arguments: arguments)
            }
        }
    }

    @Test
    func unknownValueCannotFallBackToAValidLegacyScenario() {
        #expect(throws: HermeticFixtureAccountScenarioSelectorError.unknownValue) {
            try HermeticFixtureAccountScenarioSelector.resolveExplicit(arguments: [
                "-FixtureAccountScenario", "activeMidlevel",
                "-UITestScenario", "reviewSmallKana"
            ])
        }
    }

    @Test(arguments: ["newUser", "activeMidLevel"])
    func repeatedSelectorRejectsIdenticalAndConflictingValues(_ secondValue: String) {
        #expect(throws: HermeticFixtureAccountScenarioSelectorError.repeatedSelector) {
            try HermeticFixtureAccountScenarioSelector.resolveExplicit(arguments: [
                "-FixtureAccountScenario", "newUser",
                "-FixtureAccountScenario", secondValue
            ])
        }
    }

    @Test
    func malformedExplicitSelectionsRemainInsideTheProductionDenyBoundary() {
        let malformedSelections = [
            ["-FixtureAccountScenario"],
            ["-FixtureAccountScenario", "activeMidlevel"],
            ["-FixtureAccountScenario", "newUser", "-FixtureAccountScenario", "newUser"],
            ["-FixtureAccountScenario", "newUser", "-FixtureAccountScenario", "activeMidLevel"]
        ]

        for arguments in malformedSelections {
            #expect(HermeticFixtureProcessBoundary.isFixtureMode(
                arguments: arguments,
                environment: [:]
            ))
            #expect(ProductionDependencyConstructionAudit.disposition(
                for: .rootRuntime,
                arguments: arguments,
                environment: [:]
            ) == .blocked)
        }
    }
}
