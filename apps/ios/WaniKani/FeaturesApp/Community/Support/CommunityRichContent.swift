import Foundation

struct CommunityPostDocument: Equatable, Sendable {
    enum Status: Equatable, Sendable {
        case complete
        case limited
        case cancelled
    }

    let blocks: [CommunityPostBlock]
    let links: [CommunityPostLink]
    let status: Status

    var plainText: String {
        text(includingFallbackLabels: true)
    }

    var searchText: String {
        text(includingFallbackLabels: false)
    }

    private func text(includingFallbackLabels: Bool) -> String {
        text(in: blocks, includingFallbackLabels: includingFallbackLabels)
    }

    private func text(
        in blocks: [CommunityPostBlock],
        includingFallbackLabels: Bool
    ) -> String {
        blocks.compactMap { block -> String? in
            switch block.kind {
            case .heading(_, let text), .paragraph(let text):
                return text
            case .listItem(let marker, let depth, let text):
                return String(repeating: "  ", count: depth) + marker + " " + text
            case .quote(let text):
                return "Quote: " + text
            case .code(let text):
                return "Code:\n" + text
            case .media(let media):
                return "Image: " + media.alternative
            case .spoiler:
                // Summaries and malformed fallback have no user reveal context.
                return includingFallbackLabels ? "Concealed spoiler" : nil
            case .disclosure(let disclosure):
                let body = text(
                    in: disclosure.blocks,
                    includingFallbackLabels: includingFallbackLabels
                )
                return body.isEmpty
                    ? disclosure.summary
                    : disclosure.summary + "\n\n" + body
            case .unsupported(let label, let text):
                if includingFallbackLabels {
                    return [label, text].compactMap { $0 }.joined(separator: ": ")
                }
                return text
            }
        }
        .joined(separator: "\n\n")
    }
}

private enum CommunityPostMandatoryCopy {
    static let safetyFallbackLabel = "Community content truncated for safety"
    static let malformedFallbackLabel = "Malformed community content"
    static let linkOmissionLabel = "Additional link actions omitted"
    static let linkOmissionText =
        "Some links remain readable text without a native action."

    static let longestFallbackReserve = [
        safetyFallbackLabel.count + 2,
        malformedFallbackLabel.count + 2,
        linkOmissionLabel.count + 2 + linkOmissionText.count + 2
    ].max() ?? 1
}

struct CommunityPostParsingLimits: Equatable, Sendable {
    let inputBytes: Int
    let nodeCount: Int
    let depth: Int
    let blocks: Int
    let textCharacters: Int
    let links: Int

    static let minimumTestingTextCharacters =
        CommunityPostMandatoryCopy.longestFallbackReserve

    var regularTextCharacters: Int {
        max(
            textCharacters - CommunityPostMandatoryCopy.safetyFallbackLabel.count - 2,
            0
        )
    }

    private init(
        inputBytes: Int,
        nodeCount: Int,
        depth: Int,
        blocks: Int,
        textCharacters: Int,
        links: Int
    ) {
        self.inputBytes = inputBytes
        self.nodeCount = nodeCount
        self.depth = depth
        self.blocks = blocks
        self.textCharacters = textCharacters
        self.links = links
    }

    static let production = CommunityPostParsingLimits(
        inputBytes: 256 * 1_024,
        nodeCount: 4_096,
        depth: 64,
        blocks: 512,
        textCharacters: 65_536,
        links: 12
    )

    static func testing(
        inputBytes: Int = production.inputBytes,
        nodeCount: Int = production.nodeCount,
        depth: Int = production.depth,
        blocks: Int = production.blocks,
        textCharacters: Int = production.textCharacters,
        links: Int = production.links
    ) -> CommunityPostParsingLimits {
        CommunityPostParsingLimits(
            inputBytes: max(inputBytes, 1),
            nodeCount: max(nodeCount, 1),
            depth: max(depth, 1),
            blocks: max(blocks, 1),
            textCharacters: max(textCharacters, minimumTestingTextCharacters),
            links: max(links, 1)
        )
    }
}

struct CommunityPostBlock: Identifiable, Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case heading(level: Int, text: String)
        case paragraph(String)
        case listItem(marker: String, depth: Int, text: String)
        case quote(String)
        case code(String)
        case media(CommunityPostMedia)
        case spoiler(CommunityPostSpoiler)
        case disclosure(CommunityPostDisclosure)
        case unsupported(label: String, text: String?)
    }

    let id: Int
    let kind: Kind
}

struct CommunityPostSpoiler: Equatable, Sendable {
    let blocks: [CommunityPostBlock]
    let links: [CommunityPostLink]
}

struct CommunityPostDisclosure: Equatable, Sendable {
    let summary: String
    let blocks: [CommunityPostBlock]
    let links: [CommunityPostLink]
    let initiallyExpanded: Bool
}

struct CommunityPostMedia: Equatable, Sendable {
    enum Source: Equatable, Sendable {
        case fixtureSystemImage(String)
        case remotePlaceholder
        case rejected
    }

    let source: Source
    let alternative: String
}

enum CommunityPostDocumentParser {
    private static let communityBaseURL = URL(string: "https://community.wanikani.com")!
    private static let fixtureSystemImages: Set<String> = [
        "doc.text.image", "person.3.fill", "photo"
    ]

    static func document(
        from html: String,
        allowsFixtureMedia: Bool = false,
        limits: CommunityPostParsingLimits = .production,
        isCancelled: @escaping () -> Bool = { false },
        onTokenizationCompleted: () -> Void = {}
    ) -> CommunityPostDocument {
        var builder = CommunityBoundedHTMLTreeBuilder(
            limits: limits,
            isCancelled: isCancelled
        )
        let result = builder.build(from: html)
        guard result.wasCancelled == false else {
            return CommunityPostDocument(blocks: [], links: [], status: .cancelled)
        }
        onTokenizationCompleted()
        var transformer = CommunityHTMLDocumentTransformer(
            baseURL: communityBaseURL,
            limits: limits,
            fixtureSystemImages: allowsFixtureMedia ? fixtureSystemImages : [],
            isCancelled: isCancelled
        )
        let transformed = transformer.transform(
            root: result.root,
            inputWasLimited: result.reachedSafetyLimit
        )
        guard result.wasMalformed,
              transformed.status != CommunityPostDocument.Status.cancelled,
              transformed.status != CommunityPostDocument.Status.limited else {
            return transformed
        }
        // Malformed fallback can only reuse already-sanitized semantic text. Raw
        // HTML would risk reintroducing payload that active-tag suppression removed.
        let fallbackTextBudget = max(
            limits.textCharacters
                - CommunityPostMandatoryCopy.malformedFallbackLabel.count - 2,
            0
        )
        let fallbackText = String(transformed.searchText.prefix(fallbackTextBudget))
        return CommunityPostDocument(
            blocks: [
                CommunityPostBlock(
                    id: 0,
                    kind: .unsupported(
                        label: CommunityPostMandatoryCopy.malformedFallbackLabel,
                        text: fallbackText.isEmpty ? nil : fallbackText
                    )
                )
            ],
            links: [],
            status: .complete
        )
    }
}

private struct CommunityHTMLBuildResult {
    let root: CommunityHTMLNode
    let reachedSafetyLimit: Bool
    let wasMalformed: Bool
    let wasCancelled: Bool
}

private struct CommunityBoundedHTMLTreeBuilder {
    private enum Tag {
        case start(name: String, attributes: [String: String], selfClosing: Bool)
        case end(name: String)
        case ignored
    }

    private static let activeNames: Set<String> = [
        "script", "style", "iframe", "object", "embed"
    ]
    private static let voidNames: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input",
        "link", "meta", "param", "source", "track", "wbr"
    ]
    private static let maximumTokenNameCharacters = 128

    private let limits: CommunityPostParsingLimits
    private let isCancelled: () -> Bool
    private var nodeCount = 1
    private var textCharacterCount = 0
    private var reachedSafetyLimit = false
    private var wasMalformed = false
    private var wasCancelled = false

    init(limits: CommunityPostParsingLimits, isCancelled: @escaping () -> Bool) {
        self.limits = limits
        self.isCancelled = isCancelled
    }

    mutating func build(from html: String) -> CommunityHTMLBuildResult {
        let boundedBytes = Array(html.utf8.prefix(limits.inputBytes + 1))
        if boundedBytes.count > limits.inputBytes { reachedSafetyLimit = true }
        let source = String(decoding: boundedBytes.prefix(limits.inputBytes), as: UTF8.self)
        let root = CommunityHTMLNode(name: "community-root", attributes: [:])
        var stack = [root]
        var activeStack: [String] = []
        var index = source.startIndex

        while index < source.endIndex, reachedSafetyLimit == false {
            guard isCancelled() == false else {
                wasCancelled = true
                break
            }
            guard source[index] == "<" else {
                let end = source[index...].firstIndex(of: "<") ?? source.endIndex
                if activeStack.isEmpty {
                    guard let current = stack.last else {
                        wasMalformed = true
                        break
                    }
                    appendText(String(source[index..<end]), to: current)
                }
                index = end
                continue
            }
            if source[index...].hasPrefix("<!--") {
                guard let range = source.range(of: "-->", range: index..<source.endIndex) else {
                    wasMalformed = true
                    break
                }
                index = range.upperBound
                continue
            }
            guard let tagEnd = scanTagEnd(in: source, from: index) else {
                if wasCancelled == false { wasMalformed = true }
                break
            }
            let tag = parseTag(String(source[index...tagEnd]))
            index = source.index(after: tagEnd)

            if activeStack.isEmpty == false {
                // Only a matching top tag ends suppression. Mismatched active
                // closers keep the scanner fail-closed through the remaining input.
                switch tag {
                case .start(let name, _, _)
                    where Self.activeNames.contains(name)
                        && Self.voidNames.contains(name) == false:
                    guard activeStack.count < limits.depth else {
                        reachedSafetyLimit = true
                        continue
                    }
                    activeStack.append(name)
                case .end(let name) where activeStack.last == name:
                    activeStack.removeLast()
                default:
                    break
                }
                continue
            }

            switch tag {
            case .ignored:
                continue
            case .end(let name):
                guard let match = stack.lastIndex(where: { $0.name == name }), match > 0 else {
                    continue
                }
                stack.removeSubrange(match..<stack.count)
            case .start(let name, let attributes, let selfClosing):
                if Self.activeNames.contains(name) {
                    guard let current = stack.last else {
                        wasMalformed = true
                        break
                    }
                    let placeholder = CommunityHTMLNode(
                        name: "community-unsafe",
                        attributes: ["data-tag": name]
                    )
                    guard appendElement(placeholder, to: current) else { continue }
                    // HTML ignores self-closing syntax on non-void elements.
                    // A cooked `<script/>` therefore remains active until its
                    // matching end tag instead of exposing following payload.
                    if Self.voidNames.contains(name) == false {
                        activeStack.append(name)
                    }
                    continue
                }
                autoCloseOptionalElement(name, stack: &stack)
                guard stack.count <= limits.depth else {
                    reachedSafetyLimit = true
                    continue
                }
                let node = CommunityHTMLNode(name: name, attributes: attributes)
                guard let current = stack.last else {
                    wasMalformed = true
                    break
                }
                guard appendElement(node, to: current) else { continue }
                if selfClosing == false, Self.voidNames.contains(name) == false {
                    stack.append(node)
                }
            }
        }

        if reachedSafetyLimit == false, wasCancelled == false,
           (activeStack.isEmpty == false || stack.count > 1) {
            wasMalformed = true
        }
        return CommunityHTMLBuildResult(
            root: root,
            reachedSafetyLimit: reachedSafetyLimit,
            wasMalformed: wasMalformed,
            wasCancelled: wasCancelled
        )
    }

    private mutating func appendText(_ source: String, to node: CommunityHTMLNode) {
        let decoded = CommunityHTMLEntityDecoder.decode(source)
        guard decoded.isEmpty == false else { return }
        guard nodeCount < limits.nodeCount else {
            reachedSafetyLimit = true
            return
        }
        let remaining = limits.textCharacters - textCharacterCount
        guard remaining > 0 else {
            reachedSafetyLimit = true
            return
        }
        let bounded = String(decoded.prefix(remaining))
        if bounded.count < decoded.count { reachedSafetyLimit = true }
        nodeCount += 1
        textCharacterCount += bounded.count
        if case .text(let existing) = node.children.last {
            node.children[node.children.count - 1] = .text(existing + bounded)
        } else {
            node.children.append(.text(bounded))
        }
    }

    private mutating func appendElement(
        _ child: CommunityHTMLNode,
        to parent: CommunityHTMLNode
    ) -> Bool {
        guard nodeCount < limits.nodeCount else {
            reachedSafetyLimit = true
            return false
        }
        nodeCount += 1
        parent.children.append(.element(child))
        return true
    }

    private mutating func scanTagEnd(in source: String, from start: String.Index) -> String.Index? {
        var index = source.index(after: start)
        var quote: Character?
        var inspected = 0
        while index < source.endIndex {
            if inspected.isMultiple(of: 256), isCancelled() {
                wasCancelled = true
                return nil
            }
            let character = source[index]
            if let currentQuote = quote {
                if character == currentQuote { quote = nil }
            } else if character == "\"" || character == "'" {
                quote = character
            } else if character == ">" {
                return index
            }
            inspected += 1
            index = source.index(after: index)
        }
        return nil
    }

    private mutating func parseTag(_ rawTag: String) -> Tag {
        guard rawTag.count >= 3 else { return .ignored }
        var body = rawTag.dropFirst().dropLast()
        body = body.drop(while: { $0.isWhitespace })
        guard body.isEmpty == false else { return .ignored }
        if body.first == "!" || body.first == "?" { return .ignored }
        if body.first == "/" {
            body = body.dropFirst().drop(while: { $0.isWhitespace })
            let rawName = body.prefix { Self.isNameCharacter($0) }
            guard rawName.count <= Self.maximumTokenNameCharacters else {
                reachedSafetyLimit = true
                return .ignored
            }
            let name = rawName.lowercased()
            return name.isEmpty ? .ignored : .end(name: name)
        }

        let rawName = body.prefix { Self.isNameCharacter($0) }
        guard rawName.count <= Self.maximumTokenNameCharacters else {
            reachedSafetyLimit = true
            return .ignored
        }
        let name = rawName.lowercased()
        guard name.isEmpty == false else { return .ignored }
        var remainder = body.dropFirst(name.count)
        let selfClosing = remainder.drop(while: { $0.isWhitespace }).last == "/"
        if selfClosing, let slash = remainder.lastIndex(of: "/") {
            remainder = remainder[..<slash]
        }
        var attributes: [String: String] = [:]
        while remainder.isEmpty == false, attributes.count < 64 {
            remainder = remainder.drop(while: { $0.isWhitespace })
            if remainder.first == "/" { break }
            let rawAttributeName = remainder.prefix {
                $0.isWhitespace == false && $0 != "=" && $0 != "/"
            }
            guard rawAttributeName.count <= Self.maximumTokenNameCharacters else {
                reachedSafetyLimit = true
                return .ignored
            }
            let attributeName = rawAttributeName.lowercased()
            guard attributeName.isEmpty == false else { break }
            remainder = remainder.dropFirst(attributeName.count)
            remainder = remainder.drop(while: { $0.isWhitespace })
            var value = ""
            if remainder.first == "=" {
                remainder = remainder.dropFirst().drop(while: { $0.isWhitespace })
                if let quote = remainder.first, quote == "\"" || quote == "'" {
                    remainder = remainder.dropFirst()
                    let end = remainder.firstIndex(of: quote) ?? remainder.endIndex
                    value = String(remainder[..<end])
                    remainder = end == remainder.endIndex
                        ? remainder[end...]
                        : remainder[remainder.index(after: end)...]
                } else {
                    let rawValue = remainder.prefix { $0.isWhitespace == false }
                    value = String(rawValue)
                    remainder = remainder.dropFirst(rawValue.count)
                }
            }
            if attributes[attributeName] == nil {
                attributes[attributeName] = CommunityHTMLEntityDecoder.decode(value)
            }
        }
        if attributes.count == 64,
           remainder.drop(while: { $0.isWhitespace }).isEmpty == false {
            reachedSafetyLimit = true
            return .ignored
        }
        return .start(name: name, attributes: attributes, selfClosing: selfClosing)
    }

    private func autoCloseOptionalElement(
        _ incomingName: String,
        stack: inout [CommunityHTMLNode]
    ) {
        guard let current = stack.last else { return }
        if (incomingName == "p" && current.name == "p")
            || (incomingName == "li" && current.name == "li") {
            stack.removeLast()
        }
    }

    private static func isNameCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "-" || character == ":"
    }
}

private enum CommunityHTMLEntityDecoder {
    private static let named: [String: String] = [
        "amp": "&", "apos": "'", "bull": "•", "copy": "©", "gt": ">",
        "hellip": "…", "laquo": "«", "ldquo": "“", "lsquo": "‘", "lt": "<",
        "mdash": "—", "middot": "·", "nbsp": " ", "ndash": "–", "quot": "\"",
        "raquo": "»", "rdquo": "”", "reg": "®", "rsquo": "’", "trade": "™"
    ]

    static func decode(_ source: String) -> String {
        var result = ""
        var index = source.startIndex
        while index < source.endIndex {
            guard source[index] == "&",
                  let semicolon = source[index...].prefix(34).firstIndex(of: ";") else {
                result.append(source[index])
                index = source.index(after: index)
                continue
            }
            let nameStart = source.index(after: index)
            let name = String(source[nameStart..<semicolon])
            if let decoded = decodeEntity(name) {
                result += decoded
                index = source.index(after: semicolon)
            } else {
                result.append("&")
                index = nameStart
            }
        }
        return result
    }

    private static func decodeEntity(_ name: String) -> String? {
        if name.hasPrefix("#x") || name.hasPrefix("#X") {
            return scalar(String(name.dropFirst(2)), radix: 16)
        }
        if name.hasPrefix("#") {
            return scalar(String(name.dropFirst()), radix: 10)
        }
        return named[name.lowercased()]
    }

    private static func scalar(_ value: String, radix: Int) -> String? {
        guard let number = UInt32(value, radix: radix),
              let scalar = UnicodeScalar(number),
              CharacterSet.controlCharacters.contains(scalar) == false
                || scalar == "\n" || scalar == "\t" else {
            return nil
        }
        return String(scalar)
    }
}
private final class CommunityHTMLNode {
    enum Child {
        case text(String)
        case element(CommunityHTMLNode)
    }

    let name: String
    let attributes: [String: String]
    var children: [Child] = []

    init(name: String, attributes: [String: String]) {
        self.name = name.lowercased()
        self.attributes = attributes.reduce(into: [:]) { normalized, attribute in
            let key = attribute.key.lowercased()
            if normalized[key] == nil {
                normalized[key] = attribute.value
            }
        }
    }
}

private struct CommunityHTMLDocumentTransformer {
    private struct LinkScopeSnapshot {
        let pendingInvalidLinkLabels: [String]
        let pendingUnsupportedInlineNodes: [(label: String, text: String?)]
        let omittedLinkActions: Bool
        let linkGroupStartIndex: Int
    }

    private let baseURL: URL
    private let limits: CommunityPostParsingLimits
    private let fixtureSystemImages: Set<String>
    private let isCancelled: () -> Bool
    private var blocks: [CommunityPostBlock] = []
    private var links: [CommunityPostLink] = []
    private var seenLinkURLs: Set<String> = []
    private var pendingInvalidLinkLabels: [String] = []
    private var pendingUnsupportedInlineNodes: [(label: String, text: String?)] = []
    private var reachedSafetyLimit = false
    private var wasCancelled = false
    private var omittedLinkActions = false
    private var renderedTextCharacters = 0
    private var nextBlockID = 0
    private var emittedBlockCount = 0
    private var emittedLinkCount = 0
    private var currentLinkGroupStartIndex = 0
    private var spoilerDepth = 0

    init(
        baseURL: URL,
        limits: CommunityPostParsingLimits,
        fixtureSystemImages: Set<String>,
        isCancelled: @escaping () -> Bool
    ) {
        self.baseURL = baseURL
        self.limits = limits
        self.fixtureSystemImages = fixtureSystemImages
        self.isCancelled = isCancelled
    }

    mutating func transform(
        root: CommunityHTMLNode,
        inputWasLimited: Bool
    ) -> CommunityPostDocument {
        reachedSafetyLimit = inputWasLimited
        if isCancelled() {
            wasCancelled = true
            return cancelledDocument
        }
        if reachedSafetyLimit == false {
            process(children: root.children)
        }
        guard wasCancelled == false else { return cancelledDocument }
        drainInvalidLinkFallbacks()
        guard wasCancelled == false else { return cancelledDocument }
        if omittedLinkActions, reachedSafetyLimit == false {
            appendBlock(
                .unsupported(
                    label: CommunityPostMandatoryCopy.linkOmissionLabel,
                    text: CommunityPostMandatoryCopy.linkOmissionText
                )
            )
        }
        if reachedSafetyLimit {
            appendSafetyNotice(
                .unsupported(
                    label: CommunityPostMandatoryCopy.safetyFallbackLabel,
                    text: nil
                )
            )
        }
        guard isCancelled() == false else { return cancelledDocument }
        return CommunityPostDocument(
            blocks: blocks,
            links: links,
            status: reachedSafetyLimit ? .limited : .complete
        )
    }

    private var cancelledDocument: CommunityPostDocument {
        CommunityPostDocument(blocks: [], links: [], status: .cancelled)
    }

    private mutating func stopRequested() -> Bool {
        if reachedSafetyLimit { return true }
        if isCancelled() {
            wasCancelled = true
            return true
        }
        return false
    }

    private mutating func process(children: [CommunityHTMLNode.Child]) {
        for child in children {
            guard stopRequested() == false else { return }
            switch child {
            case .text(let value):
                appendTextBlock(.paragraph(normalizedInlineText(value)))
            case .element(let node):
                process(node: node)
            }
        }
    }

    private mutating func process(node: CommunityHTMLNode) {
        guard stopRequested() == false else { return }
        if isSpoiler(node) {
            processSpoiler(node)
            return
        }
        switch node.name {
        case "h1", "h2", "h3", "h4", "h5", "h6":
            let level = Int(node.name.dropFirst()) ?? 3
            if containsSpoiler(node.children) {
                processFlow(children: node.children, style: .heading(level))
            } else {
                appendTextBlock(.heading(level: level, text: inlineText(from: node.children)))
                drainInvalidLinkFallbacks()
            }
        case "p":
            processFlow(children: node.children, style: .paragraph)
        case "blockquote":
            processFlow(children: node.children, style: .quote)
        case "ul":
            processList(node, ordered: false, depth: 0)
        case "ol":
            processList(node, ordered: true, depth: 0)
        case "pre":
            if containsSpoiler(node.children) {
                processFlow(children: node.children, style: .code)
            } else {
                let code = rawText(from: node.children)
                    .trimmingCharacters(in: .newlines)
                appendTextBlock(.code(code))
            }
        case "img":
            if isEmoji(node) {
                appendTextBlock(.paragraph(imageAlternative(node)))
            } else {
                appendBlock(.media(media(from: node)))
            }
        case "details":
            processDetails(node)
        case "aside" where hasClass("quote", node: node):
            process(children: node.children)
        case "summary":
            if containsSpoiler(node.children) {
                processFlow(children: node.children, style: .heading(3))
            } else {
                appendTextBlock(.heading(level: 3, text: inlineText(from: node.children)))
                drainInvalidLinkFallbacks()
            }
        case "div", "section", "article", "main", "header", "footer":
            process(children: node.children)
        case "community-unsafe":
            let tag = node.attributes["data-tag"] ?? "active"
            appendBlock(.unsupported(label: "Unsafe \(tag) content removed", text: nil))
        case "hr":
            appendBlock(.unsupported(label: "Section break", text: nil))
        default:
            if containsSpoiler(node.children) {
                processFlow(children: node.children, style: .paragraph)
                return
            }
            let text = inlineText(from: node.children)
            appendBlock(
                .unsupported(
                    label: "Unsupported \(node.name) content",
                    text: text.isEmpty ? nil : text
                )
            )
            drainInvalidLinkFallbacks()
        }
    }

    private mutating func processSpoiler(_ node: CommunityHTMLNode) {
        guard reserveBlockSlot(),
              boundedToRemainingText(.paragraph("Concealed spoiler")) != nil else {
            reachedSafetyLimit = true
            return
        }
        let spoilerID = nextBlockID
        nextBlockID += 1
        let bodyStartIndex = blocks.count
        let linkStartIndex = links.count
        let parentLinkScope = beginDisclosureLinkScope(linkStartIndex: linkStartIndex)
        // A concealed URL must not suppress an independently visible link, or
        // inherit its label. Deduplication stays local to this reveal boundary.
        let parentSeenLinkURLs = seenLinkURLs
        seenLinkURLs = []
        spoilerDepth += 1
        processFlow(children: node.children, style: .paragraph)
        spoilerDepth -= 1
        drainInvalidLinkFallbacks()
        _ = appendCurrentLinkOmissionIfNeeded()
        let spoiler = CommunityPostSpoiler(
            blocks: Array(blocks[bodyStartIndex...]),
            links: Array(links[linkStartIndex...])
        )
        blocks.removeSubrange(bodyStartIndex...)
        links.removeSubrange(linkStartIndex...)
        seenLinkURLs = parentSeenLinkURLs
        restoreLinkScope(parentLinkScope)
        blocks.append(CommunityPostBlock(id: spoilerID, kind: .spoiler(spoiler)))
    }

    private mutating func processDetails(_ node: CommunityHTMLNode) {
        guard reserveBlockSlot() else { return }

        let summaryNode = node.children.compactMap { child -> CommunityHTMLNode? in
            guard case .element(let element) = child,
                  element.name == "summary" else { return nil }
            return element
        }.first
        let disclosureLinkStartIndex = links.count
        let parentLinkScope = beginDisclosureLinkScope(
            linkStartIndex: disclosureLinkStartIndex
        )
        let sourceSummary = summaryNode.map { inlineText(from: $0.children) } ?? "Details"
        let fallbackSummary = sourceSummary.isEmpty ? "Details" : sourceSummary
        guard case .heading(_, let boundedSummary)? = boundedToRemainingText(
            .heading(level: 3, text: fallbackSummary)
        ) else {
            links.removeSubrange(disclosureLinkStartIndex...)
            restoreLinkScope(parentLinkScope)
            reachedSafetyLimit = true
            return
        }

        let disclosureIndex = blocks.count
        let disclosureID = nextBlockID
        nextBlockID += 1
        blocks.append(
            CommunityPostBlock(
                id: disclosureID,
                kind: .disclosure(
                    CommunityPostDisclosure(
                        summary: boundedSummary,
                        blocks: [],
                        links: [],
                        initiallyExpanded: node.attributes["open"] != nil
                    )
                )
            )
        )

        let bodyStartIndex = blocks.count
        drainInvalidLinkFallbacks()
        let summaryPublishedLinkOmission = appendCurrentLinkOmissionIfNeeded()
        // A spoiler in a details title cannot become the disclosure label.
        // Keep its reveal control at the beginning of the expanded section.
        if let summaryNode {
            for child in separatingSpoilers(in: summaryNode.children) {
                if case .element(let spoiler) = child, isSpoiler(spoiler) {
                    processSpoiler(spoiler)
                }
            }
        }
        let bodyChildren = node.children.filter { child in
            guard case .element(let element) = child else { return true }
            guard let summaryNode else { return true }
            return element !== summaryNode
        }
        process(children: bodyChildren)
        drainInvalidLinkFallbacks()
        if summaryPublishedLinkOmission {
            omittedLinkActions = false
        } else {
            _ = appendCurrentLinkOmissionIfNeeded()
        }
        let bodyBlocks = Array(blocks[bodyStartIndex...])
        let disclosureLinks = Array(links[disclosureLinkStartIndex...])
        blocks.removeSubrange(bodyStartIndex...)
        links.removeSubrange(disclosureLinkStartIndex...)
        restoreLinkScope(parentLinkScope)
        blocks[disclosureIndex] = CommunityPostBlock(
            id: disclosureID,
            kind: .disclosure(
                CommunityPostDisclosure(
                    summary: boundedSummary,
                    blocks: bodyBlocks,
                    links: disclosureLinks,
                    initiallyExpanded: node.attributes["open"] != nil
                )
            )
        )
    }

    private mutating func beginDisclosureLinkScope(
        linkStartIndex: Int
    ) -> LinkScopeSnapshot {
        let snapshot = LinkScopeSnapshot(
            pendingInvalidLinkLabels: pendingInvalidLinkLabels,
            pendingUnsupportedInlineNodes: pendingUnsupportedInlineNodes,
            omittedLinkActions: omittedLinkActions,
            linkGroupStartIndex: currentLinkGroupStartIndex
        )
        pendingInvalidLinkLabels = []
        pendingUnsupportedInlineNodes = []
        omittedLinkActions = false
        currentLinkGroupStartIndex = linkStartIndex
        return snapshot
    }

    private mutating func restoreLinkScope(_ snapshot: LinkScopeSnapshot) {
        pendingInvalidLinkLabels = snapshot.pendingInvalidLinkLabels
        pendingUnsupportedInlineNodes = snapshot.pendingUnsupportedInlineNodes
        omittedLinkActions = snapshot.omittedLinkActions
        currentLinkGroupStartIndex = snapshot.linkGroupStartIndex
    }

    private mutating func appendCurrentLinkOmissionIfNeeded() -> Bool {
        guard omittedLinkActions, reachedSafetyLimit == false else { return false }
        appendBlock(
            .unsupported(
                label: CommunityPostMandatoryCopy.linkOmissionLabel,
                text: CommunityPostMandatoryCopy.linkOmissionText
            )
        )
        omittedLinkActions = false
        return true
    }

    private enum FlowStyle {
        case paragraph
        case quote
        case heading(Int)
        case code
    }

    private mutating func processFlow(
        children: [CommunityHTMLNode.Child],
        style: FlowStyle
    ) {
        var buffer = ""

        func blockKind(for text: String) -> CommunityPostBlock.Kind {
            switch style {
            case .paragraph: .paragraph(text)
            case .quote: .quote(text)
            case .heading(let level): .heading(level: level, text: text)
            case .code: .code(text)
            }
        }

        for child in separatingSpoilers(in: children) {
            guard stopRequested() == false else { return }
            guard case .element(let node) = child else {
                buffer += rawInlineText(from: [child])
                continue
            }

            if isSpoiler(node) {
                appendTextBlock(blockKind(for: normalizedInlineText(buffer)))
                buffer = ""
                processSpoiler(node)
            } else if spoilerDepth > 0, node.name == "p" || node.name == "div" {
                // A block wrapper must not flatten a nested details section into
                // visible text when its enclosing spoiler is revealed.
                appendTextBlock(blockKind(for: normalizedInlineText(buffer)))
                buffer = ""
                processFlow(children: node.children, style: style)
            } else if spoilerDepth > 0, node.name == "a",
                      containsMedia(node.children) {
                appendTextBlock(blockKind(for: normalizedInlineText(buffer)))
                buffer = ""
                processFlow(children: node.children, style: style)
                let label = normalizedInlineText(rawText(from: node.children))
                registerLink(node, label: label)
            } else if spoilerDepth > 0,
                      ["p", "div", "strong", "b", "em", "i", "span"]
                        .contains(node.name),
                      containsMedia(node.children) {
                appendTextBlock(blockKind(for: normalizedInlineText(buffer)))
                buffer = ""
                processFlow(children: node.children, style: style)
            } else if node.name == "img", isEmoji(node) == false {
                appendTextBlock(blockKind(for: normalizedInlineText(buffer)))
                buffer = ""
                appendBlock(.media(media(from: node)))
            } else if node.name == "community-unsafe" {
                appendTextBlock(blockKind(for: normalizedInlineText(buffer)))
                buffer = ""
                process(node: node)
            } else if node.name == "p" || node.name == "div" {
                let segment = rawInlineText(from: node.children)
                if normalizedInlineText(buffer).isEmpty == false,
                   normalizedInlineText(segment).isEmpty == false {
                    buffer += "\u{E000}"
                }
                buffer += segment
            } else if ["ul", "ol", "pre", "blockquote"].contains(node.name)
                        || (node.name == "details"
                            && (spoilerDepth > 0 || containsSpoiler(node.children))) {
                appendTextBlock(blockKind(for: normalizedInlineText(buffer)))
                buffer = ""
                process(node: node)
            } else {
                buffer += rawInlineText(from: [child])
            }
        }

        appendTextBlock(blockKind(for: normalizedInlineText(buffer)))
        drainInvalidLinkFallbacks()
    }

    private mutating func processList(
        _ node: CommunityHTMLNode,
        ordered: Bool,
        depth: Int
    ) {
        let items = node.children.compactMap { child -> CommunityHTMLNode? in
            guard case .element(let element) = child, element.name == "li" else {
                return nil
            }
            return element
        }

        for (index, item) in items.enumerated() {
            guard stopRequested() == false else { return }
            var buffer = ""
            var emittedPrimarySegment = false

            func marker() -> String {
                guard emittedPrimarySegment == false else { return "↳" }
                return ordered ? "\(index + 1)." : "•"
            }

            for child in separatingSpoilers(in: item.children) {
                guard stopRequested() == false else { return }
                guard case .element(let childNode) = child else {
                    buffer += rawInlineText(from: [child])
                    continue
                }

                if isSpoiler(childNode) {
                    let itemText = normalizedInlineText(buffer)
                    if itemText.isEmpty == false {
                        appendBlock(.listItem(marker: marker(), depth: depth, text: itemText))
                        emittedPrimarySegment = true
                    }
                    buffer = ""
                    processSpoiler(childNode)
                } else if ["details", "blockquote", "pre"].contains(childNode.name),
                          containsSpoiler(childNode.children) {
                    let itemText = normalizedInlineText(buffer)
                    if itemText.isEmpty == false {
                        appendBlock(.listItem(marker: marker(), depth: depth, text: itemText))
                        emittedPrimarySegment = true
                    }
                    buffer = ""
                    process(node: childNode)
                } else if childNode.name == "ul" || childNode.name == "ol" {
                    let itemText = normalizedInlineText(buffer)
                    if itemText.isEmpty == false {
                        appendBlock(
                            .listItem(marker: marker(), depth: depth, text: itemText)
                        )
                        emittedPrimarySegment = true
                    }
                    buffer = ""
                    processList(
                        childNode,
                        ordered: childNode.name == "ol",
                        depth: depth + 1
                    )
                } else if childNode.name == "img", isEmoji(childNode) == false {
                    let itemText = normalizedInlineText(buffer)
                    if itemText.isEmpty == false {
                        appendBlock(
                            .listItem(marker: marker(), depth: depth, text: itemText)
                        )
                        emittedPrimarySegment = true
                    }
                    buffer = ""
                    appendBlock(.media(media(from: childNode)))
                } else {
                    buffer += rawInlineText(from: [child])
                }
            }

            let itemText = normalizedInlineText(buffer)
            if itemText.isEmpty == false {
                appendBlock(.listItem(marker: marker(), depth: depth, text: itemText))
            }
            drainInvalidLinkFallbacks()
        }
    }

    private mutating func inlineText(
        from children: [CommunityHTMLNode.Child]
    ) -> String {
        normalizedInlineText(rawInlineText(from: children))
    }

    private mutating func rawInlineText(
        from children: [CommunityHTMLNode.Child]
    ) -> String {
        guard stopRequested() == false else { return "" }
        var result = ""
        for child in children {
            guard stopRequested() == false else { return result }
            switch child {
            case .text(let text):
                result += text
            case .element(let node):
                // Defensive boundary for labels/fallback paths that only accept
                // strings. Structured flow retains the separate reveal control.
                if isSpoiler(node) { continue }
                switch node.name {
                case "br":
                    result += "\u{E000}"
                case "img":
                    if isEmoji(node) {
                        result += imageAlternative(node)
                    }
                case "a":
                    let label = normalizedInlineText(rawInlineText(from: node.children))
                    result += label
                    // Label-only paths (notably details summaries) must not
                    // publish an enclosing hidden link before its reveal control.
                    if containsSpoiler(node.children) == false {
                        registerLink(node, label: label)
                    }
                case "strong", "b", "em", "i", "span", "code", "small",
                     "kbd", "mark", "time", "del", "s", "u", "sub", "sup":
                    result += rawInlineText(from: node.children)
                default:
                    let text = normalizedInlineText(rawInlineText(from: node.children))
                    result += text
                    if pendingUnsupportedInlineNodes.count < limits.blocks {
                        pendingUnsupportedInlineNodes.append(
                            (
                                label: "Unsupported \(node.name) content",
                                text: text.isEmpty ? nil : boundedFallbackText(text)
                            )
                        )
                    } else {
                        reachedSafetyLimit = true
                    }
                }
            }
        }
        return result
    }

    private mutating func rawText(from children: [CommunityHTMLNode.Child]) -> String {
        guard stopRequested() == false else { return "" }
        var result = ""
        for child in children {
            guard stopRequested() == false else { return result }
            switch child {
            case .text(let text):
                result += text
            case .element(let node):
                if isSpoiler(node) { continue }
                result += node.name == "br" ? "\n" : rawText(from: node.children)
            }
        }
        return result
    }

    private mutating func registerLink(_ node: CommunityHTMLNode, label: String) {
        guard emittedLinkCount < limits.links else {
            if label.isEmpty == false { omittedLinkActions = true }
            return
        }
        guard let href = node.attributes["href"] else {
            registerInvalidLinkLabel(label)
            return
        }
        if href.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("#") {
            guard label.isEmpty == false else { return }
            if pendingUnsupportedInlineNodes.count < limits.blocks {
                pendingUnsupportedInlineNodes.append(
                    (
                        label: "Unsupported in-topic anchor link",
                        text: boundedFallbackText(label)
                    )
                )
            } else {
                reachedSafetyLimit = true
            }
            return
        }
        guard let url = URL(string: href, relativeTo: baseURL)?.absoluteURL else {
            registerInvalidLinkLabel(label)
            return
        }

        let identity = url.absoluteString
        guard seenLinkURLs.insert(identity).inserted else { return }
        let boundedLabel = boundedLinkLabel(
            label.isEmpty ? (url.host ?? "Community link") : label
        )
        let destination = CommunityLinkPolicy.destination(for: url)
        guard consumeLinkPresentation(
            label: boundedLabel,
            destination: destination
        ) else {
            reachedSafetyLimit = true
            return
        }
        links.append(
            CommunityPostLink(
                url: url,
                label: boundedLabel,
                destination: destination
            )
        )
        emittedLinkCount += 1
    }

    private mutating func registerInvalidLinkLabel(_ label: String) {
        if label.isEmpty == false, pendingInvalidLinkLabels.count < limits.links {
            pendingInvalidLinkLabels.append(label)
        } else if label.isEmpty == false {
            omittedLinkActions = true
        }
    }

    private func media(from node: CommunityHTMLNode) -> CommunityPostMedia {
        let alternative = imageAlternative(node)
        if let symbol = node.attributes["data-fixture-symbol"],
           fixtureSystemImages.contains(symbol) {
            return CommunityPostMedia(
                source: .fixtureSystemImage(symbol),
                alternative: alternative
            )
        }

        guard let sourceValue = node.attributes["src"],
              let sourceURL = URL(string: sourceValue, relativeTo: baseURL)?.absoluteURL,
              sourceURL.scheme?.lowercased() == "https",
              sourceURL.user == nil,
              sourceURL.password == nil else {
            return CommunityPostMedia(source: .rejected, alternative: alternative)
        }
        return CommunityPostMedia(source: .remotePlaceholder, alternative: alternative)
    }

    private func imageAlternative(_ node: CommunityHTMLNode) -> String {
        let alternative = normalizedInlineText(node.attributes["alt"] ?? "")
        return alternative.isEmpty
            ? "Image without description"
            : String(alternative.prefix(512))
    }

    private func isEmoji(_ node: CommunityHTMLNode) -> Bool {
        (node.attributes["class"] ?? "")
            .split(whereSeparator: \.isWhitespace)
            .contains { $0.lowercased() == "emoji" }
    }

    private func hasClass(_ expected: String, node: CommunityHTMLNode) -> Bool {
        (node.attributes["class"] ?? "")
            .split(whereSeparator: \.isWhitespace)
            .contains { $0.lowercased() == expected }
    }

    private func isSpoiler(_ node: CommunityHTMLNode) -> Bool {
        (node.name == "span" || node.name == "div")
            && (node.attributes["class"] ?? "")
                .split(whereSeparator: \.isWhitespace).contains("spoiler")
    }

    private func containsSpoiler(_ children: [CommunityHTMLNode.Child]) -> Bool {
        children.contains { child in
            guard case .element(let node) = child else { return false }
            return isSpoiler(node) || containsSpoiler(node.children)
        }
    }

    private func containsMedia(_ children: [CommunityHTMLNode.Child]) -> Bool {
        children.contains { child in
            guard case .element(let node) = child else { return false }
            return node.name == "img" || containsMedia(node.children)
        }
    }

    /// Split flow wrappers, keeping their attributes inside each segment.
    /// An anchor around a spoiler follows its text into the concealed link scope.
    private mutating func separatingSpoilers(
        in children: [CommunityHTMLNode.Child]
    ) -> [CommunityHTMLNode.Child] {
        var result: [CommunityHTMLNode.Child] = []
        for child in children {
            guard stopRequested() == false else { break }
            guard case .element(let node) = child,
                  isSpoiler(node) == false,
                  ["details", "ul", "ol", "pre", "blockquote"]
                    .contains(node.name) == false,
                  containsSpoiler(node.children) else {
                result.append(child)
                continue
            }
            for segment in separatingSpoilers(in: node.children) {
                let wrapper = CommunityHTMLNode(name: node.name, attributes: node.attributes)
                if case .element(let spoiler) = segment, isSpoiler(spoiler) {
                    wrapper.children = spoiler.children
                    let concealed = CommunityHTMLNode(name: spoiler.name, attributes: spoiler.attributes)
                    // These wrappers already render as plain native text. Do not
                    // let one flatten revealed media back into an inline string.
                    let plainInlineWrapper = ["strong", "b", "em", "i", "span",
                        "small", "kbd", "mark", "time", "del", "s", "u", "sub", "sup"]
                        .contains(node.name)
                    concealed.children = plainInlineWrapper
                        ? spoiler.children : [.element(wrapper)]
                    result.append(.element(concealed))
                } else {
                    wrapper.children = [segment]
                    result.append(.element(wrapper))
                }
            }
        }
        return result
    }

    private mutating func appendTextBlock(_ kind: CommunityPostBlock.Kind) {
        switch kind {
        case .heading(let level, let text):
            guard text.isEmpty == false else { return }
            appendBlock(.heading(level: level, text: text))
        case .paragraph(let text):
            guard text.isEmpty == false else { return }
            appendBlock(.paragraph(text))
        case .quote(let text):
            guard text.isEmpty == false else { return }
            appendBlock(.quote(text))
        default:
            appendBlock(kind)
        }
    }

    private mutating func appendBlock(_ kind: CommunityPostBlock.Kind) {
        guard stopRequested() == false else { return }
        guard reserveBlockSlot() else { return }
        guard let boundedKind = boundedToRemainingText(kind) else {
            reachedSafetyLimit = true
            return
        }
        blocks.append(CommunityPostBlock(id: nextBlockID, kind: boundedKind))
        nextBlockID += 1
    }

    private mutating func reserveBlockSlot() -> Bool {
        guard emittedBlockCount < limits.blocks else {
            reachedSafetyLimit = true
            return false
        }
        emittedBlockCount += 1
        return true
    }

    private mutating func appendSafetyNotice(_ kind: CommunityPostBlock.Kind) {
        if blocks.isEmpty == false { renderedTextCharacters += 2 }
        blocks.append(CommunityPostBlock(id: nextBlockID, kind: kind))
        renderedTextCharacters += CommunityPostMandatoryCopy.safetyFallbackLabel.count
        nextBlockID += 1
    }

    private mutating func drainInvalidLinkFallbacks() {
        pendingInvalidLinkLabels.forEach { label in
            guard stopRequested() == false else { return }
            appendBlock(
                .unsupported(label: "Invalid link destination removed", text: label)
            )
        }
        pendingInvalidLinkLabels.removeAll()
        pendingUnsupportedInlineNodes.forEach { fallback in
            guard stopRequested() == false else { return }
            appendBlock(
                .unsupported(
                    label: fallback.label,
                    text: fallback.text
                )
            )
        }
        pendingUnsupportedInlineNodes.removeAll()
    }

    private func boundedFallbackText(_ text: String) -> String {
        let maximumCharacters = 4_000
        guard text.count > maximumCharacters else { return text }
        return String(text.prefix(maximumCharacters)) + "…"
    }

    private func boundedLinkLabel(_ label: String) -> String {
        guard label.count > 256 else { return label }
        return String(label.prefix(256)) + "…"
    }

    private mutating func consumeLinkPresentation(
        label: String,
        destination: CommunityLinkDestination
    ) -> Bool {
        let regularBudget = limits.regularTextCharacters
        let header = links.count == currentLinkGroupStartIndex ? "LinksPost links" : ""
        let detail: String
        switch destination {
        case .communityHome:
            detail = "Community home"
        case .topic(_, let postNumber):
            detail = postNumber.map { "Community topic, post \($0)" }
                ?? "Community topic"
        case .category:
            detail = "Community category"
        case .user:
            detail = "Community user"
        case .externalConfirmation(let host):
            detail = host
        case .rejected:
            detail = "Blocked unsafe link"
        }
        // Both tappable and rejected rows render the accessibility label as
        // "label, detail"; the comma-space must participate in the same cap.
        let cost = header.count + label.count + 2 + detail.count
        guard cost <= max(regularBudget - renderedTextCharacters, 0) else {
            return false
        }
        renderedTextCharacters += cost
        return true
    }

    private mutating func boundedToRemainingText(
        _ kind: CommunityPostBlock.Kind
    ) -> CommunityPostBlock.Kind? {
        let regularBudget = limits.regularTextCharacters
        let fixedText: String
        let originalText: String
        switch kind {
        case .heading(let level, let text):
            fixedText = ""
            originalText = text
            return boundedKind(
                fixedText: fixedText,
                payload: originalText,
                regularBudget: regularBudget,
                build: { .heading(level: level, text: $0) }
            )
        case .paragraph(let text):
            fixedText = ""
            originalText = text
            return boundedKind(
                fixedText: fixedText,
                payload: originalText,
                regularBudget: regularBudget,
                build: CommunityPostBlock.Kind.paragraph
            )
        case .listItem(let marker, let depth, let text):
            fixedText = String(repeating: "  ", count: depth) + marker + " "
            originalText = text
            return boundedKind(
                fixedText: fixedText,
                payload: originalText,
                regularBudget: regularBudget,
                build: { .listItem(marker: marker, depth: depth, text: $0) }
            )
        case .quote(let text):
            fixedText = "Quote: "
            originalText = text
            return boundedKind(
                fixedText: fixedText,
                payload: originalText,
                regularBudget: regularBudget,
                build: CommunityPostBlock.Kind.quote
            )
        case .code(let text):
            fixedText = "Code:\n"
            originalText = text
            return boundedKind(
                fixedText: fixedText,
                payload: originalText,
                regularBudget: regularBudget,
                build: CommunityPostBlock.Kind.code
            )
        case .media(let media):
            fixedText = "Image: " + mediaPresentationLabel(for: media.source)
            originalText = media.alternative
            return boundedKind(
                fixedText: fixedText,
                payload: originalText,
                regularBudget: regularBudget,
                build: {
                    .media(
                        CommunityPostMedia(
                            source: media.source,
                            alternative: $0
                        )
                    )
                }
            )
        case .disclosure, .spoiler:
            // Container labels and bodies are bounded before they are wrapped.
            return nil
        case .unsupported(let label, let text):
            fixedText = label + (text == nil ? "" : ": ")
            originalText = text ?? ""
            return boundedKind(
                fixedText: fixedText,
                payload: originalText,
                regularBudget: regularBudget,
                build: {
                    .unsupported(label: label, text: text == nil ? nil : $0)
                }
            )
        }
    }

    private mutating func boundedKind(
        fixedText: String,
        payload: String,
        regularBudget: Int,
        build: (String) -> CommunityPostBlock.Kind
    ) -> CommunityPostBlock.Kind? {
        let remaining = max(regularBudget - renderedTextCharacters, 0)
        let separatorCost = blocks.isEmpty ? 0 : 2
        let fixedCost = fixedText.count + separatorCost
        guard fixedCost <= remaining else { return nil }
        let payloadBudget = remaining - fixedCost
        let boundedPayload = String(payload.prefix(payloadBudget))
        guard payload.isEmpty || boundedPayload.isEmpty == false else { return nil }
        renderedTextCharacters += fixedCost + boundedPayload.count
        if boundedPayload.count < payload.count { reachedSafetyLimit = true }
        return build(boundedPayload)
    }

    private func mediaPresentationLabel(for source: CommunityPostMedia.Source) -> String {
        switch source {
        case .fixtureSystemImage:
            "Local fixture image"
        case .remotePlaceholder:
            "Remote image not loaded in native safe mode"
        case .rejected:
            "Unsafe media source blocked"
        }
    }

    private func normalizedInlineText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "[ \\t\\r\\n]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " *\u{E000} *", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
