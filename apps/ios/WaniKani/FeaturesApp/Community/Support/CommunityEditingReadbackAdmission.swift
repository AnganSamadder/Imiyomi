/// Pure selection for the explicitly scoped, fixture-only edit readback journey.
/// Root retains account/network admission and must enforce the edit predicates.
struct CommunityEditingReadbackAdmission: Equatable, Sendable {
    static let argument = "-FixtureCommunityEditReadback"

    enum AdmissionError: Error, Equatable, Sendable { case invalidSelection }

    private init() {}

    static func resolve(arguments: [String], scenarioRawValue: String) throws -> Self? {
        let count = arguments.filter { $0 == argument }.count
        guard count > 0 else { return nil }
        guard count == 1,
              arguments.filter({ $0 == "-FixtureAccount" }).count == 1,
              scenarioRawValue == "communityLoaded",
              !arguments.contains("-FixtureScriptState"),
              !arguments.contains(where: {
                  $0.hasPrefix("-FixtureCommunityRead") || $0.hasPrefix("-FixtureCommunitySpoiler")
              }) else {
            throw AdmissionError.invalidSelection
        }

        // The root resolves the full scenario catalog first. Here an explicit
        // selector must agree with this one admitted scenario, without logging it.
        let selectors = arguments.indices.filter { arguments[$0] == "-FixtureAccountScenario" }
        guard selectors.count <= 1 else { throw AdmissionError.invalidSelection }
        if let selector = selectors.first {
            guard arguments.indices.contains(selector + 1),
                  arguments[selector + 1] == "communityLoaded" else {
                throw AdmissionError.invalidSelection
            }
        }
        return Self()
    }

    func canEditPost(topicID: Int, postID: Int) -> Bool {
        topicID == 1003 && postID == 1
    }

    func canEditTopic(topicID: Int) -> Bool { false }
}
