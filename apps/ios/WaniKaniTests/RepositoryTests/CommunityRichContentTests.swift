import Foundation
import Testing
@testable import WaniKani

@Suite("Community safe rich content")
struct CommunityRichContentTests {
    @Test("Discourse details preserve collapsed and open disclosure semantics")
    func test_document_discourseDetails_preservesDisclosureStateAndRichBody() {
        let collapsed = CommunityPostDocumentParser.document(
            from: """
            <details>
              <summary>Kana resources</summary>
              <p>Start here.</p>
              <ul><li>Hiragana</li><li>Katakana</li></ul>
              <pre><code>かな</code></pre>
            </details>
            """
        )
        let expanded = CommunityPostDocumentParser.document(
            from: "<details open><summary>More</summary><blockquote>Quoted</blockquote></details>"
        )

        #expect(
            collapsed.blocks.map(\.kind) == [
                .disclosure(
                    CommunityPostDisclosure(
                        summary: "Kana resources",
                        blocks: [
                            CommunityPostBlock(id: 1, kind: .paragraph("Start here.")),
                            CommunityPostBlock(
                                id: 2,
                                kind: .listItem(marker: "•", depth: 0, text: "Hiragana")
                            ),
                            CommunityPostBlock(
                                id: 3,
                                kind: .listItem(marker: "•", depth: 0, text: "Katakana")
                            ),
                            CommunityPostBlock(id: 4, kind: .code("かな"))
                        ],
                        links: [],
                        initiallyExpanded: false
                    )
                )
            ]
        )
        #expect(
            expanded.blocks.map(\.kind) == [
                .disclosure(
                    CommunityPostDisclosure(
                        summary: "More",
                        blocks: [CommunityPostBlock(id: 1, kind: .quote("Quoted"))],
                        links: [],
                        initiallyExpanded: true
                    )
                )
            ]
        )
        #expect(collapsed.plainText.contains("Kana resources"))
        #expect(collapsed.searchText.contains("Hiragana"))
    }

    @Test("Collapsed disclosure owns its link actions instead of publishing them globally")
    func test_document_collapsedDisclosureLink_keepsActionInsideDisclosure() {
        let document = CommunityPostDocumentParser.document(
            from: """
            <details>
              <summary><a href="/t/summary/69">Resources</a> <a href="https://[broken">broken</a></summary>
              <p>Read <a href="/t/related/70/2">the related reply</a>.</p>
            </details>
            <p>Open <a href="/t/outside/71">the outside topic</a>.</p>
            """
        )

        #expect(document.links.map(\.label) == ["the outside topic"])
        guard case .disclosure(let disclosure) = document.blocks.first?.kind else {
            Issue.record("Expected a disclosure as the first source block")
            return
        }
        #expect(disclosure.initiallyExpanded == false)
        #expect(disclosure.summary == "Resources broken")
        #expect(
            disclosure.blocks.map(\.kind) == [
                .unsupported(label: "Invalid link destination removed", text: "broken"),
                .paragraph("Read the related reply.")
            ]
        )
        #expect(disclosure.links.map(\.label) == ["Resources", "the related reply"])
        #expect(
            disclosure.links.map(\.destination) == [
                .topic(topicID: 69, postNumber: nil),
                .topic(topicID: 70, postNumber: 2)
            ]
        )
        #expect(
            document.blocks.dropFirst().map(\.kind)
                == [.paragraph("Open the outside topic.")]
        )
    }

    @Test("Nested disclosures keep outer summary fallbacks and omissions in the outer scope")
    func test_document_nestedDisclosureSummaryFallbacks_restoreExactParentScope() {
        let document = CommunityPostDocumentParser.document(
            from: """
            <details>
              <summary><a href="https://[broken">broken</a> <a href="/t/outer/10">Outer</a> <a href="/t/overflow/11">overflow</a></summary>
              <details>
                <summary><a href="/t/inner/12">Inner</a></summary>
                <p>Nested body.</p>
              </details>
            </details>
            """,
            limits: .testing(links: 1)
        )

        #expect(document.links.isEmpty)
        guard case .disclosure(let outer) = document.blocks.first?.kind else {
            Issue.record("Expected the outer disclosure")
            return
        }
        #expect(outer.summary == "broken Outer overflow")
        #expect(outer.links.map(\.label) == ["Outer"])
        #expect(
            outer.blocks.prefix(2).map(\.kind) == [
                .unsupported(label: "Invalid link destination removed", text: "broken"),
                .unsupported(
                    label: "Additional link actions omitted",
                    text: "Some links remain readable text without a native action."
                )
            ]
        )
        guard case .disclosure(let inner) = outer.blocks.last?.kind else {
            Issue.record("Expected the nested disclosure after outer summary feedback")
            return
        }
        #expect(inner.summary == "Inner")
        #expect(inner.links.isEmpty)
        #expect(
            inner.blocks.map(\.kind) == [
                .unsupported(
                    label: "Additional link actions omitted",
                    text: "Some links remain readable text without a native action."
                ),
                .paragraph("Nested body.")
            ]
        )
    }

    @Test("Disclosure bodies participate in the global block safety limit")
    func test_document_manyDisclosureBlocks_enforcesGlobalBlockLimit() {
        let document = CommunityPostDocumentParser.document(
            from: "<details><summary>Many</summary>"
                + String(repeating: "<p>Body</p>", count: 10)
                + "</details>",
            limits: .testing(blocks: 3)
        )

        #expect(document.status == .limited)
        #expect(
            document.blocks.first?.kind == .disclosure(
                CommunityPostDisclosure(
                    summary: "Many",
                    blocks: [
                        CommunityPostBlock(id: 1, kind: .paragraph("Body")),
                        CommunityPostBlock(id: 2, kind: .paragraph("Body"))
                    ],
                    links: [],
                    initiallyExpanded: false
                )
            )
        )
        #expect(
            document.blocks.last?.kind == .unsupported(
                label: "Community content truncated for safety",
                text: nil
            )
        )
    }

    @Test("Supported blocks preserve semantic source order and nested list depth")
    func test_document_supportedBlocks_preservesSemanticOrder() {
        let html = """
        <h2>Guide</h2>
        <p>Hello <strong>friend</strong> <a class="mention" href="/u/kana">@kana</a> 👋</p>
        <blockquote>Remember <em>this</em>.</blockquote>
        <ul>
          <li>One<ul><li>Nested</li></ul></li>
          <li>Two</li>
        </ul>
        <ol><li>First</li></ol>
        <pre><code>let x = 1
        print(x)</code></pre>
        """

        let document = CommunityPostDocumentParser.document(from: html)

        #expect(
            document.blocks.map(\.kind) == [
                .heading(level: 2, text: "Guide"),
                .paragraph("Hello friend @kana 👋"),
                .quote("Remember this."),
                .listItem(marker: "•", depth: 0, text: "One"),
                .listItem(marker: "•", depth: 1, text: "Nested"),
                .listItem(marker: "•", depth: 0, text: "Two"),
                .listItem(marker: "1.", depth: 0, text: "First"),
                .code("let x = 1\nprint(x)")
            ]
        )
        #expect(document.links.map(\.destination) == [.user(username: "kana")])
        #expect(document.plainText.contains("Quote: Remember this.") == true)
        #expect(document.plainText.contains("Code:\nlet x = 1\nprint(x)") == true)
    }

    @Test("Link controls and visible labels share one policy-backed document")
    func test_document_links_preservesLabelsAndPolicyDecisions() {
        let html = """
        <p>
          Read <a href="/t/related/70/2">Related reply</a>
          and <a href="javascript:alert(1)">Unsafe destination</a>,
          while <a href="https://[broken">Malformed destination</a> is removed.
        </p>
        """

        let document = CommunityPostDocumentParser.document(from: html)

        #expect(document.blocks.map(\.kind) == [
            .paragraph(
                "Read Related reply and Unsafe destination, while Malformed destination is removed."
            ),
            .unsupported(
                label: "Invalid link destination removed",
                text: "Malformed destination"
            )
        ])
        #expect(document.links.map(\.label) == ["Related reply", "Unsafe destination"])
        #expect(
            document.links.map(\.destination) == [
                .topic(topicID: 70, postNumber: 2),
                .rejected
            ]
        )
        #expect(CommunityPostLinkExtractor.links(from: html) == document.links)
    }

    @Test("Fragment-only links remain visible without becoming Community Home actions")
    func test_document_fragmentOnlyLink_exposesUnsupportedNonAction() {
        let document = CommunityPostDocumentParser.document(
            from: ##"<p>Jump to <a href="#post_2">the reply</a>.</p>"##
        )

        #expect(document.blocks.map(\.kind) == [
            .paragraph("Jump to the reply."),
            .unsupported(
                label: "Unsupported in-topic anchor link",
                text: "the reply"
            )
        ])
        #expect(document.links.isEmpty)
    }

    @Test("Links beyond the native action bound remain explicit non-actions")
    func test_document_linksBeyondBound_exposesVisibleOmission() {
        let anchors = (1...13).map { index in
            "<a href=\"/t/item/\(index)\">Link \(index)</a>"
        }
        let document = CommunityPostDocumentParser.document(
            from: "<p>\(anchors.joined(separator: " "))</p>"
        )

        #expect(document.links.count == 12)
        #expect(
            document.blocks.last?.kind == .unsupported(
                label: "Additional link actions omitted",
                text: "Some links remain readable text without a native action."
            )
        )
    }

    @Test("Media is classified without fetching and always has an alternative")
    func test_document_media_usesLocalFixtureOrNonNetworkFallback() {
        let html = """
        <p>Before <img class="emoji" alt=":wave:" src="/emoji/wave.png"> after.</p>
        <img data-fixture-symbol="photo" alt="Fixture chart">
        <img src="https://cdn.example.org/chart.png" alt="Remote chart">
        <img src="javascript:alert(1)">
        """

        let document = CommunityPostDocumentParser.document(
            from: html,
            allowsFixtureMedia: true
        )

        #expect(document.blocks.map(\.kind) == [
            .paragraph("Before :wave: after."),
            .media(
                CommunityPostMedia(
                    source: .fixtureSystemImage("photo"),
                    alternative: "Fixture chart"
                )
            ),
            .media(
                CommunityPostMedia(
                    source: .remotePlaceholder,
                    alternative: "Remote chart"
                )
            ),
            .media(
                CommunityPostMedia(
                    source: .rejected,
                    alternative: "Image without description"
                )
            )
        ])
    }

    @Test("Executable and unknown nodes become visible bounded fallbacks")
    func test_document_unsafeAndUnknownNodes_neverExposeExecutablePayload() {
        let html = """
        <p>Before.</p>
        <script>stealSecret()</script>
        <iframe src="https://attacker.example">hidden owner data</iframe>
        <p>Inline <custom-chip>Choice A</custom-chip> remains readable.</p>
        <poll>Choice B</poll>
        <p>After.</p>
        """

        let document = CommunityPostDocumentParser.document(from: html)

        #expect(document.blocks.map(\.kind) == [
            .paragraph("Before."),
            .unsupported(label: "Unsafe script content removed", text: nil),
            .unsupported(label: "Unsafe iframe content removed", text: nil),
            .paragraph("Inline Choice A remains readable."),
            .unsupported(label: "Unsupported custom-chip content", text: "Choice A"),
            .unsupported(label: "Unsupported poll content", text: "Choice B"),
            .paragraph("After.")
        ])
        #expect(document.plainText.contains("stealSecret") == false)
        #expect(document.plainText.contains("hidden owner data") == false)
    }

    @Test("Malformed fragments degrade to a non-executable visible fallback")
    func test_document_malformedFragment_returnsSafeFallback() {
        let document = CommunityPostDocumentParser.document(
            from: "<p>Readable text <strong>continues"
        )

        #expect(document.blocks.map(\.kind) == [
            .unsupported(
                label: "Malformed community content",
                text: "Readable text continues"
            )
        ])
        #expect(document.plainText.contains("<strong>") == false)
        #expect(document.links.isEmpty)
        #expect(
            CommunityPostTextParser.plainText(
                from: "<p>Readable text <strong>continues"
            ) == "Readable text continues"
        )
    }

    @Test("Every parser resource limit stops work with one bounded fallback")
    func test_document_adversarialInputs_enforcesEveryResourceLimit() {
        let cases: [(String, CommunityPostParsingLimits)] = [
            (
                String(repeating: "x", count: 80),
                .testing(inputBytes: 32)
            ),
            (
                String(repeating: "<span>x</span>", count: 20),
                .testing(nodeCount: 8)
            ),
            (
                String(repeating: "<span>", count: 20) + "x"
                    + String(repeating: "</span>", count: 20),
                .testing(depth: 6)
            ),
            (
                String(repeating: "<p>x</p>", count: 20),
                .testing(blocks: 5)
            ),
            (
                "<p>" + String(repeating: "visible ", count: 20) + "</p>",
                .testing(textCharacters: 32)
            )
        ]

        for (html, limits) in cases {
            let document = CommunityPostDocumentParser.document(
                from: html,
                limits: limits
            )
            let safetyFallbacks = document.blocks.filter {
                $0.kind == .unsupported(
                    label: "Community content truncated for safety",
                    text: nil
                )
            }

            #expect(document.status == .limited)
            #expect(safetyFallbacks.count == 1)
            #expect(document.blocks.count <= limits.blocks + 1)
            #expect(document.plainText.count <= limits.textCharacters)
        }
    }

    @Test("Post-cap links produce one bounded omission instead of per-link growth")
    func test_document_manyLinks_boundsLinksAndOmissionState() {
        let html = "<p>" + (1...100).map { index in
            "<a href=\"/t/item/\(index)\">Link \(index)</a>"
        }.joined(separator: " ") + "</p>"
        let limits = CommunityPostParsingLimits.testing(
            inputBytes: 50_000,
            nodeCount: 1_000,
            links: 4
        )

        let document = CommunityPostDocumentParser.document(from: html, limits: limits)

        #expect(document.links.count == 4)
        #expect(
            document.blocks.filter {
                $0.kind == .unsupported(
                    label: "Additional link actions omitted",
                    text: "Some links remain readable text without a native action."
                )
            }.count == 1
        )
    }

    @Test("Valid cooked HTML accepts named entities and boolean attributes")
    func test_document_discourseHTMLSyntax_preservesContent() {
        let document = CommunityPostDocumentParser.document(
            from: "<details open><summary>Trademark&trade;</summary><p>Body&nbsp;text</p></details>"
        )

        #expect(document.status == .complete)
        #expect(document.blocks.map(\.kind) == [
            .disclosure(
                CommunityPostDisclosure(
                    summary: "Trademark™",
                    blocks: [
                        CommunityPostBlock(id: 1, kind: .paragraph("Body text"))
                    ],
                    links: [],
                    initiallyExpanded: true
                )
            )
        ])
    }

    @Test("Discourse quote wrappers remain one semantic quote")
    func test_document_discourseAsideQuote_preservesQuoteSemantics() {
        let document = CommunityPostDocumentParser.document(
            from: "<aside class=\"quote no-group\"><div class=\"title\">Kana said:</div><blockquote><p>Quoted reply</p></blockquote></aside>"
        )

        #expect(document.blocks.map(\.kind) == [
            .paragraph("Kana said:"),
            .quote("Quoted reply")
        ])
    }

    @Test("Malformed nested active content never reaches visible or search text")
    func test_document_malformedNestedActiveContent_removesPayload() {
        let html = "<p>Before</p><script>secret<script>nested</script><iframe>owner data</script><p>After"
        let document = CommunityPostDocumentParser.document(from: html)
        let searchText = CommunityPostTextParser.plainText(from: html)

        #expect(document.plainText.contains("secret") == false)
        #expect(document.plainText.contains("nested") == false)
        #expect(document.plainText.contains("owner data") == false)
        #expect(searchText == "Before")
    }

    @Test("Cancellation stops parsing without publishing fallback content")
    func test_document_cancelledWork_returnsCancelledDocument() {
        var checks = 0
        let document = CommunityPostDocumentParser.document(
            from: String(repeating: "<p>content</p>", count: 1_000),
            isCancelled: {
                checks += 1
                return checks > 3
            }
        )

        #expect(document.status == .cancelled)
        #expect(document.blocks.isEmpty)
        #expect(document.links.isEmpty)
    }

    @Test("Fixture symbols require explicit capability")
    func test_document_fixtureMedia_requiresExplicitCapability() {
        let html = "<img data-fixture-symbol=\"photo\" alt=\"Fixture chart\">"

        let production = CommunityPostDocumentParser.document(from: html)
        let fixture = CommunityPostDocumentParser.document(
            from: html,
            allowsFixtureMedia: true
        )

        #expect(
            production.blocks.map(\.kind) == [
                .media(
                    CommunityPostMedia(
                        source: .rejected,
                        alternative: "Fixture chart"
                    )
                )
            ]
        )
        #expect(
            fixture.blocks.map(\.kind) == [
                .media(
                    CommunityPostMedia(
                        source: .fixtureSystemImage("photo"),
                        alternative: "Fixture chart"
                    )
                )
            ]
        )
    }

    @Test("Self-closing syntax cannot bypass non-void active-content suppression")
    func test_document_selfClosingNonVoidActiveTags_suppressesPayload() {
        for tag in ["script", "style", "iframe", "object"] {
            let html = "<p>Before</p><\(tag)/>secret-\(tag)</\(tag)><p>After</p>"
            let document = CommunityPostDocumentParser.document(from: html)

            #expect(document.plainText.contains("secret-\(tag)") == false)
            #expect(document.searchText.contains("secret-\(tag)") == false)
            #expect(
                document.blocks.contains {
                    $0.kind == .unsupported(
                        label: "Unsafe \(tag) content removed",
                        text: nil
                    )
                }
            )
        }
    }

    @Test("Oversized token names stop with bounded output")
    func test_document_oversizedTagAndAttributeNames_returnsLimitedFallback() {
        let hugeName = String(repeating: "a", count: 100_000)
        let inputs = [
            "<\(hugeName)>payload</\(hugeName)>",
            "<p \(hugeName)=\"value\">payload</p>"
        ]

        for html in inputs {
            let document = CommunityPostDocumentParser.document(from: html)

            #expect(document.status == .limited)
            #expect(document.plainText.count <= CommunityPostParsingLimits.production.textCharacters)
            #expect(
                document.blocks.last?.kind == .unsupported(
                    label: "Community content truncated for safety",
                    text: nil
                )
            )
        }
    }

    @Test("Rendered text budget includes block and fallback separators")
    func test_document_multiBlockAndMalformedOutput_staysWithinTextBudget() {
        let limits = CommunityPostParsingLimits.testing(textCharacters: 80)
        let multiBlock = CommunityPostDocumentParser.document(
            from: String(repeating: "<p>1234567890</p>", count: 6),
            limits: limits
        )
        let malformed = CommunityPostDocumentParser.document(
            from: "<p>" + String(repeating: "m", count: 65_400)
        )

        #expect(multiBlock.plainText.count <= limits.textCharacters)
        #expect(
            limits.textCharacters
                == CommunityPostParsingLimits.minimumTestingTextCharacters
        )
        #expect(
            malformed.plainText.count
                <= CommunityPostParsingLimits.production.textCharacters
        )
        #expect(malformed.status == .complete)
    }

    @Test("Every link accessibility separator participates in the output budget")
    func test_document_nearLimitMixedLinks_countsAccessibilitySeparators() {
        let limits = CommunityPostParsingLimits.testing(
            textCharacters: CommunityPostParsingLimits.minimumTestingTextCharacters + 200
        )
        let firstLabel = String(repeating: "a", count: 40)
        let rejectedLabel = String(repeating: "b", count: 40)
        let fixedCostWithoutAccessibilitySeparators =
            "Links".count + "Post links".count
            + "Community topic".count + "Blocked unsafe link".count
            + firstLabel.count + rejectedLabel.count
            + firstLabel.count + 1 + rejectedLabel.count
        let tailCount = limits.regularTextCharacters
            - fixedCostWithoutAccessibilitySeparators
        #expect(tailCount > 0)
        let tail = String(repeating: "x", count: max(tailCount, 0))
        let html = "<p><a href=\"/t/item/1\">\(firstLabel)</a> "
            + "<a href=\"javascript:alert(1)\">\(rejectedLabel)</a>\(tail)</p>"

        let document = CommunityPostDocumentParser.document(
            from: html,
            limits: limits
        )

        #expect(document.status == .limited)
        #expect(document.links.count == 2)
        #expect(document.plainText.count <= limits.textCharacters)
    }

    @Test("Cancellation after tokenization stops transformation output")
    func test_document_cancelledAfterTokenization_returnsCancelledDocument() {
        var shouldCancel = false
        let document = CommunityPostDocumentParser.document(
            from: String(repeating: "<p>content</p>", count: 100),
            isCancelled: { shouldCancel },
            onTokenizationCompleted: { shouldCancel = true }
        )

        #expect(document.status == .cancelled)
        #expect(document.blocks.isEmpty)
        #expect(document.links.isEmpty)
    }

    @Test("Multi-paragraph Discourse quotes retain paragraph separation")
    func test_document_multiParagraphQuote_preservesSeparation() {
        let document = CommunityPostDocumentParser.document(
            from: "<blockquote><p>First</p><p>Second</p></blockquote>"
        )

        #expect(document.blocks.map(\.kind) == [.quote("First\nSecond")])
    }
}
