import Testing
@testable import WaniKani

struct CommunityEditingReadbackAdmissionTests {
    private let flag = CommunityEditingReadbackAdmission.argument

    @Test("Exact fixture opt-in admits only the declared compound edit identity")
    func admittedScopeIsExclusive() throws {
        let resolved = try CommunityEditingReadbackAdmission.resolve(
            arguments: ["-FixtureAccount", "-FixtureAccountScenario", "communityLoaded", flag],
            scenarioRawValue: "communityLoaded"
        )
        let selection = try #require(resolved)
        #expect(selection.canEditPost(topicID: 1003, postID: 1))
        #expect(selection.canEditPost(topicID: 1004, postID: 1) == false)
        #expect(selection.canEditPost(topicID: 1003, postID: 2) == false)
        #expect(selection.canEditTopic(topicID: 1003) == false)
        #expect(selection.canEditTopic(topicID: 1004) == false)
    }

    @Test("Absent opt-in leaves ordinary launches outside this helper's scope")
    func absentOptInDoesNotAlterOtherLaunches() throws {
        for arguments in [[], ["-FixtureAccount"], ["-FixtureAccountScenario", "newUser"],
                          ["-FixtureCommunitySpoilerContent", "static", "-FixtureScriptState", "other"]] {
            #expect(try CommunityEditingReadbackAdmission.resolve(
                arguments: arguments, scenarioRawValue: "newUser"
            ) == nil)
        }
    }

    @Test("Missing fixture mode, duplicate flags and incompatible resolved scenarios fail closed")
    func rejectsInvalidAccountAdmission() {
        let arguments = [
            [flag], ["-FixtureAccountAuthenticated", flag],
            ["-FixtureAccount", flag, flag],
            ["-FixtureAccount", "-FixtureAccount", flag]
        ]
        for arguments in arguments {
            #expect(throws: CommunityEditingReadbackAdmission.AdmissionError.invalidSelection) {
                try CommunityEditingReadbackAdmission.resolve(arguments: arguments, scenarioRawValue: "communityLoaded")
            }
        }
        for scenario in ["newUser", "communitySignedOut", "communityPermissionDenied", ""] {
            #expect(throws: CommunityEditingReadbackAdmission.AdmissionError.invalidSelection) {
                try CommunityEditingReadbackAdmission.resolve(
                    arguments: ["-FixtureAccount", flag], scenarioRawValue: scenario
                )
            }
        }
    }

    @Test("Explicit scenario must be singular, valid and agree with resolved account scope")
    func rejectsAmbiguousExplicitScenario() {
        let suffixes = [
            ["-FixtureAccountScenario"], ["-FixtureAccountScenario", ""],
            ["-FixtureAccountScenario", "-OtherFlag"], ["-FixtureAccountScenario", "unknown"],
            ["-FixtureAccountScenario", "newUser"],
            ["-FixtureAccountScenario", "communityLoaded", "-FixtureAccountScenario", "communityLoaded"],
            ["-FixtureAccountScenario", "communityLoaded", "-FixtureAccountScenario", "newUser"]
        ]
        for suffix in suffixes {
            #expect(throws: CommunityEditingReadbackAdmission.AdmissionError.invalidSelection) {
                try CommunityEditingReadbackAdmission.resolve(
                    arguments: ["-FixtureAccount", flag] + suffix, scenarioRawValue: "communityLoaded"
                )
            }
        }
        #expect(throws: CommunityEditingReadbackAdmission.AdmissionError.invalidSelection) {
            try CommunityEditingReadbackAdmission.resolve(
                arguments: ["-FixtureAccount", flag, "-FixtureAccountScenario", "communityLoaded"],
                scenarioRawValue: "communityOffline"
            )
        }
    }

    @Test("Read scripts and spoiler overlays cannot compose with write readback")
    func rejectsConflictingSelectorsBeforeParsingTheirValues() {
        let suffixes = [
            ["-FixtureScriptState"], ["-FixtureScriptState", "read.communityFeedRefresh.loaded"],
            ["-FixtureCommunityReadTarget", "latest.root.page1"],
            ["-FixtureCommunityReadContent", "loaded"],
            ["-FixtureCommunitySpoilerContent", "static"],
            ["-FixtureCommunitySpoilerContent", "reload-once"]
        ]
        for suffix in suffixes {
            #expect(throws: CommunityEditingReadbackAdmission.AdmissionError.invalidSelection) {
                try CommunityEditingReadbackAdmission.resolve(
                    arguments: ["-FixtureAccount", flag] + suffix, scenarioRawValue: "communityLoaded"
                )
            }
        }
    }

    @Test("Scoped recovery outcome flags remain usable without read or spoiler overrides")
    func admitsExistingLocalRecoveryOutcomes() throws {
        for outcome in ["-FixtureCommunityEditHoldFirstRequest", "-FixtureCommunityEditResponseLostNotAcceptedOnce",
                        "-FixtureCommunityEditResponseLostAcceptedOnce", "-FixtureCommunityEditOfflineOnce"] {
            let selection = try CommunityEditingReadbackAdmission.resolve(
                arguments: ["-UITesting", "-FixtureAccount", "-FixtureAccountAuthenticated", flag, outcome],
                scenarioRawValue: "communityLoaded"
            )
            #expect(selection?.canEditPost(topicID: 1003, postID: 1) == true)
        }
    }
}
