import Foundation
import WaniKaniCore

#if DEBUG
/// Closed, read-only overlay; resolved before fixture storage is opened.
enum CommunitySpoilerFixtureSelection: String, Sendable {
    case fixed = "static"
    case reloadOnce = "reload-once"

    enum AdmissionError: Error { case invalidSelection }

    static func resolve(
        arguments: [String], scenario: FixtureAccountScenario
    ) throws -> Self? {
        let flag = "-FixtureCommunitySpoilerContent"
        let positions = arguments.indices.filter { arguments[$0] == flag }
        guard let position = positions.first else { return nil }
        guard positions.count == 1,
              arguments.contains("-FixtureAccount"), scenario == .communityLoaded,
              arguments.contains("-FixtureScriptState") == false,
              arguments.contains(where: { $0.hasPrefix("-FixtureCommunityRead") }) == false,
              arguments.indices.contains(position + 1),
              let selection = Self(rawValue: arguments[position + 1]) else {
            throw AdmissionError.invalidSelection
        }
        do {
            if let explicit = try HermeticFixtureAccountScenarioSelector.resolveExplicit(arguments: arguments),
               explicit.rawValue != scenario.rawValue {
                throw AdmissionError.invalidSelection
            }
        } catch {
            throw AdmissionError.invalidSelection
        }
        return selection
    }
}

/// Non-sensitive local content. No transport, credential or persistence dependency.
enum CommunitySpoilerFixturePayloads {
    static let topicID = 1_003
    static let postIDs = [940_401, 940_402]
    static let html = """
    <h2>Synthetic spoiler acceptance — revision A</h2>
    <p>Visible before. <span class="spoiler">Synthetic answer A.</span> Visible after.</p>
    <p>Second independent answer: <span class="spoiler">Synthetic answer B.</span></p>
    <div class="spoiler"><div>
      <p>Synthetic outer answer. <span class="spoiler">Synthetic nested answer.</span></p>
      <p><a href="/t/fixture-navigation-and-links/9001">Synthetic hidden native destination</a></p>
      <img data-fixture-symbol="doc.text.image" alt="Synthetic hidden diagram">
      <details><summary>Synthetic inner resources</summary>
        <p>Synthetic details answer remains separately collapsed.</p>
      </details>
    </div></div>
    <details><summary>Synthetic neighboring details</summary><p>Visible details answer.</p></details>
    <p>Visible end.</p>
    """

    static func detail(
        topic: CommunityTopic,
        filter: CommunityTopicPostFilter = .all,
        isReplacement: Bool = false
    ) -> CommunityTopicDetail {
        let firstHTML = isReplacement
            ? html.replacingOccurrences(of: "revision A", with: "revision B")
                .replacingOccurrences(of: "Synthetic answer A.", with: "Synthetic replacement answer.")
            : html
        let first = CommunityPost(
            id: postIDs[0], cookedHTML: firstHTML,
            authorUsername: "spoiler-fixture", postNumber: 1,
            authorDisplayName: "Spoiler Fixture",
            canLike: false, canBookmark: false, canEdit: false
        )
        let second = CommunityPost(
            id: postIDs[1],
            cookedHTML: "<p>Independent second post. <span class=\"spoiler\">Synthetic second-post answer.</span> End of second post.</p>",
            authorUsername: "spoiler-fixture", postNumber: 2,
            canLike: false, canBookmark: false, canEdit: false
        )
        let posts = filter == .all ? [first, second] : [second]
        return CommunityTopicDetail(
            topic: topic, posts: posts, orderedPostIDs: posts.map(\.id),
            canReply: false, canEditMetadata: false
        )
    }
}
#endif
