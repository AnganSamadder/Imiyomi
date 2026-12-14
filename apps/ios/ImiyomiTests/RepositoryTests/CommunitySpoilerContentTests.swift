import Foundation
import Testing
@testable import WaniKani

struct CommunitySpoilerContentTests {
    @Test("A block wrapper inside a spoiler preserves closed details and their links")
    func test_document_spoilerBlockWrapper_preservesNestedDetailsBoundary() throws {
        let document = CommunityPostDocumentParser.document(from: """
        <div class="spoiler"><div><p>Before details.</p>
        <details><summary>Resources</summary><p>Answer
        <a href="/t/answer/42">Answer destination</a></p></details>
        <p>After details.</p></div></div>
        """)
        let spoiler = try #require(document.blocks.compactMap { block in
            if case .spoiler(let value) = block.kind { return value }
            return nil
        }.first)
        #expect(spoiler.blocks.first?.kind == .paragraph("Before details."))
        #expect(spoiler.blocks.last?.kind == .paragraph("After details."))
        let disclosure = try #require(spoiler.blocks.compactMap { block in
            if case .disclosure(let value) = block.kind { return value }
            return nil
        }.first)
        #expect(disclosure.summary == "Resources")
        #expect(disclosure.initiallyExpanded == false)
        #expect(disclosure.blocks.map(\.kind) == [.paragraph("Answer Answer destination")])
        #expect(disclosure.links.map(\.label) == ["Answer destination"])
        #expect(spoiler.links.isEmpty)
        #expect(document.links.isEmpty)
        #expect(document.plainText.contains("Answer") == false)
    }

    @Test("Cooked spoilers do not expose their text, media alternatives, or links")
    func test_document_spoiler_keepsConcealedContentOutOfPublicSummary() {
        let document = CommunityPostDocumentParser.document(from: """
        <p>Before <span class="spoiler">hidden answer
        <a href="/t/secret/42">hidden destination</a>
        <img src="https://example.com/image.png" alt="hidden image"></span> after.</p>
        """)
        #expect(document.status == .complete)
        #expect(document.plainText.contains("Before"))
        #expect(document.plainText.contains("after."))
        #expect(document.plainText.contains("hidden") == false)
        #expect(document.searchText.contains("hidden") == false)
        #expect(document.links.isEmpty)
    }

    @Test("Malformed and budget-limited spoiler input fails closed")
    func test_document_incompleteSpoiler_doesNotExposeFallbackContent() {
        for document in [
            CommunityPostDocumentParser.document(
                from: "<p>Visible <span class='spoiler'>hidden answer</p>"
            ),
            CommunityPostDocumentParser.document(
                from: "<div class='spoiler'><p>hidden answer</p></div>",
                limits: .testing(blocks: 1)
            )
        ] {
            #expect(document.plainText.contains("hidden") == false)
            #expect(document.searchText.contains("hidden") == false)
            #expect(document.links.isEmpty)
        }
    }

    @Test("Inline wrappers preserve the concealed boundary and surrounding order")
    func test_document_wrappedInlineSpoiler_preservesBodyAndScopedLink() throws {
        let document = CommunityPostDocumentParser.document(from: """
        <p>Before <strong>bold <span class="other spoiler">answer
        <a href="/t/answer/42">destination</a><img src="https://example.com/a.png" alt="answer image">
        </span> later</strong> after.</p>
        <p><a href="/t/answer/42">Visible destination</a></p>
        """)
        let spoiler = try #require(document.blocks.compactMap { block in
            if case .spoiler(let value) = block.kind { return value }
            return nil
        }.first)
        #expect(document.blocks.first?.kind == .paragraph("Before bold"))
        #expect(document.blocks.dropFirst(2).first?.kind == .paragraph("later after."))
        #expect(spoiler.blocks.contains { $0.kind == .paragraph("answer destination") })
        #expect(spoiler.blocks.contains {
            if case .media(let media) = $0.kind { return media.alternative == "answer image" }
            return false
        })
        #expect(spoiler.links.map(\.label) == ["destination"])
        #expect(document.links.map(\.label) == ["Visible destination"])
        #expect(document.plainText.contains("answer image") == false)
    }

    @Test("Block and nested spoilers retain independent contents alongside details")
    func test_document_nestedSpoilersAndDetails_preservesContainerBoundaries() throws {
        let document = CommunityPostDocumentParser.document(from: """
        <details open><summary>Resources</summary><p>Visible introduction.</p>
        <div class="spoiler"><p>Outer answer <span class="spoiler">Inner answer</span></p>
        <ul><li>First <em><span class="spoiler">List answer</span></em> last</li></ul></div>
        </details>
        """)
        let disclosure = try #require(document.blocks.compactMap { block in
            if case .disclosure(let value) = block.kind { return value }
            return nil
        }.first)
        #expect(disclosure.initiallyExpanded)
        #expect(disclosure.summary == "Resources")
        let outer = try #require(disclosure.blocks.compactMap { block in
            if case .spoiler(let value) = block.kind { return value }
            return nil
        }.first)
        let nested = outer.blocks.compactMap { block -> CommunityPostSpoiler? in
            if case .spoiler(let value) = block.kind { return value }
            return nil
        }
        try #require(nested.count == 2)
        #expect(nested[0].blocks.map(\.kind) == [.paragraph("Inner answer")])
        #expect(nested[1].blocks.map(\.kind) == [.paragraph("List answer")])
        #expect(Set(outer.blocks.map(\.id)).count == outer.blocks.count)
        #expect(document.searchText.contains("Visible introduction."))
        #expect(document.searchText.contains("answer") == false)
    }

    @Test("Only exact cooked markers conceal; anchor wrappers keep hidden actions scoped")
    func test_document_exactMarkersAndAnchorWrapper_doesNotGuessOrExposeLinks() throws {
        let document = CommunityPostDocumentParser.document(from: """
        <p><span class="not-spoiler">Visible one</span> <span class="spoiler-blurred">Visible two</span>
        <a href="/t/answer/99"><span class="spoiler">Hidden link</span></a></p>
        """)
        #expect(document.searchText.contains("Visible one Visible two"))
        #expect(document.searchText.contains("Hidden link") == false)
        #expect(document.links.isEmpty)
        let spoiler = try #require(document.blocks.compactMap { block in
            if case .spoiler(let value) = block.kind { return value }
            return nil
        }.first)
        #expect(spoiler.links.map(\.label) == ["Hidden link"])
        let imageDocument = CommunityPostDocumentParser.document(from: """
        <div class="spoiler"><p><strong><a href="https://example.com/full.png">
        <img src="https://example.com/thumb.png" alt="hidden image"></a></strong></p></div>
        """)
        let imageSpoiler = try #require(imageDocument.blocks.compactMap { block in
            if case .spoiler(let value) = block.kind { return value }
            return nil
        }.first)
        #expect(imageDocument.links.isEmpty)
        #expect(imageDocument.plainText.contains("hidden image") == false)
        #expect(imageSpoiler.links.count == 1)
        #expect(imageSpoiler.blocks.contains {
            if case .media(let media) = $0.kind { return media.alternative == "hidden image" }
            return false
        })
    }

    @Test("Spoilers in headings and details summaries never become public labels")
    func test_document_spoilerInLabel_preservesConcealment() throws {
        let document = CommunityPostDocumentParser.document(from: """
        <h2>Heading <span class="spoiler">hidden heading</span> end</h2>
        <details><summary>Title <a href="/t/secret/42"><span class="spoiler">hidden title</span></a></summary><p>Body</p></details>
        """)
        #expect(document.plainText.contains("hidden") == false)
        #expect(document.searchText.contains("hidden") == false)
        let disclosure = try #require(document.blocks.compactMap { block in
            if case .disclosure(let value) = block.kind { return value }
            return nil
        }.first)
        #expect(disclosure.summary == "Title")
        #expect(disclosure.links.isEmpty)
        #expect(disclosure.blocks.contains {
            if case .spoiler(let value) = $0.kind {
                return value.blocks.map(\.kind) == [.paragraph("hidden title")]
            }
            return false
        })
    }
}
