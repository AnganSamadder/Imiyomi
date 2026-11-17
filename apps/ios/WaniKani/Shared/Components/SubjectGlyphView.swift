import SwiftUI
import UIKit
import WebKit
import WaniKaniCore

enum SubjectArtworkWeight {
    case regular, bold

    // Japanese bold type has stronger vertical stems than horizontal bars.
    var horizontalExpansion: CGFloat { self == .bold ? 0.030 : 0 }
    var verticalExpansion: CGFloat { self == .bold ? 0.014 : 0 }
}

enum SubjectArtworkMetrics {
    // Keep the source em, including intentional blank space in Kick and Rib Cage.
    // The extra canvas contains emboldened edge strokes without clipping them.
    static let canvasScale: CGFloat = 1.08
    static let widthScale: CGFloat = 0.90
    static let baselineOffset: CGFloat = 0.03
}

struct SubjectGlyphView: View {
    let subject: SubjectSnapshot
    var font: Font = .title2.weight(.bold)
    /// Semantic by default for text, template artwork, placeholders and loading states.
    var foregroundColor: Color = WKColor.textPrimary
    var fallbackText: String? = nil
    var allowsRetry = false
    /// Artwork has no font weight; match the bold subject typography by default.
    var artworkWeight: SubjectArtworkWeight = .bold

    var body: some View {
        Group {
            if let characters = subject.characters?.trimmingCharacters(in: .whitespacesAndNewlines),
               !characters.isEmpty {
                Text(japanese: characters)
                    .font(font)
                    .accessibilityHidden(true)
            } else if let imageURL = subject.preferredCharacterImageURL {
                // A text-measured em square keeps artwork aligned with Japanese text at every size.
                Text(japanese: "字")
                    .font(font)
                    .foregroundStyle(.clear)
                    .accessibilityLabel("")
                    .overlay {
                        GeometryReader { geometry in
                            let em = min(geometry.size.width, geometry.size.height)
                            SubjectCharacterArtwork(url: imageURL, foregroundColor: foregroundColor,
                                                    allowsRetry: allowsRetry, weight: artworkWeight,
                                                    em: em)
                                .frame(width: em * SubjectArtworkMetrics.canvasScale,
                                       height: em * SubjectArtworkMetrics.canvasScale)
                                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                        }
                    }
                    .id(imageURL)
            } else {
                Text(japanese: fallbackText ?? subject.slug)
                    .font(font)
                    .minimumScaleFactor(0.6)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(foregroundColor)
        .accessibilityHidden(!allowsRetry)
    }
}

private struct SubjectCharacterArtwork: View {
    let url: URL
    let foregroundColor: Color
    let allowsRetry: Bool
    let weight: SubjectArtworkWeight
    let em: CGFloat
    @State private var data: Data?
    @State private var failed = false
    @State private var attempt = 0

    private var localRasterImage: UIImage? {
        guard url.isFileURL, let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    var body: some View {
        Group {
            if let image = localRasterImage ?? data.flatMap({ UIImage(data: $0) }) {
                weightedRaster(Image(uiImage: image))
                    .scaleEffect(x: SubjectArtworkMetrics.widthScale, y: 1)
                    .offset(y: em * SubjectArtworkMetrics.baselineOffset)
                    .accessibilityHidden(true)
            } else if let data {
                SubjectSVGArtwork(data: data, foregroundColor: foregroundColor, weight: weight)
                    .scaleEffect(x: SubjectArtworkMetrics.widthScale, y: 1)
                    .offset(y: em * SubjectArtworkMetrics.baselineOffset)
                    .accessibilityHidden(true)
            } else if failed && allowsRetry {
                Button {
                    attempt += 1
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.title2.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Retry character image")
            } else if failed {
                Image(systemName: "photo").font(.title2.weight(.semibold))
            } else {
                ProgressView().tint(foregroundColor).accessibilityHidden(true)
            }
        }
        .task(id: attempt) {
            failed = false
            do {
                let loaded = try await SubjectArtworkLoader.load(url: url)
                try Task.checkCancellation()
                data = loaded
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
            }
        }
    }

    @ViewBuilder
    private func weightedRaster(_ image: Image) -> some View {
        let glyph = image.renderingMode(.template).resizable().scaledToFit()
            .foregroundStyle(foregroundColor)
            .padding(em * (SubjectArtworkMetrics.canvasScale - 1) / 2)
        if weight == .bold {
            glyph
                .shadow(color: foregroundColor, radius: 0, x: em * weight.horizontalExpansion)
                .shadow(color: foregroundColor, radius: 0, x: -em * weight.horizontalExpansion)
                .shadow(color: foregroundColor, radius: 0, y: em * weight.verticalExpansion)
                .shadow(color: foregroundColor, radius: 0, y: -em * weight.verticalExpansion)
        } else {
            glyph
        }
    }
}

/// Fetch separately from WebKit so artwork respects the app's transport policy.
/// SVG is rendered in an image context: scripts and nested external resources cannot run.
enum SubjectArtworkLoader {
    static func load(url: URL) async throws -> Data {
        let data: Data
        if url.isFileURL {
            data = try Data(contentsOf: url)
        } else {
            guard NetworkRequestPolicy.resolved(
                arguments: ProcessInfo.processInfo.arguments,
                environment: ProcessInfo.processInfo.environment
            ) != .denyAll else { throw URLError(.notConnectedToInternet) }
            let request = URLRequest(url: url, timeoutInterval: 20)
            let (loaded, response) = try await PolicyEnforcedURLLoader().loadData(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode)
            else { throw URLError(.badServerResponse) }
            data = loaded
        }
        guard UIImage(data: data) != nil || SubjectSVGDocument.isValid(data) else {
            throw URLError(.cannotDecodeContentData)
        }
        return data
    }
}

enum SubjectSVGDocument {
    static func isValid(_ data: Data) -> Bool {
        let delegate = SVGRootValidator()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        return parser.parse() && delegate.isSVG
    }

    static func html(data: Data, color: UIColor, weight: SubjectArtworkWeight = .bold) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let ink = "rgba(\(Int(red * 255)),\(Int(green * 255)),\(Int(blue * 255)),\(alpha))"
        // A mask preserves SVG clipping, styles and transparency while applying native ink.
        let source = "data:image/svg+xml;base64,\(data.base64EncodedString())"
        return """
        <!doctype html><html><head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:">
        <style>html,body{margin:0;width:100%;height:100%;overflow:hidden;background:transparent}
        #weight{position:absolute;left:3.7037037%;top:3.7037037%;width:92.5925926%;height:92.5925926%;filter:url('#glyph-weight')}
        #glyph{width:100%;height:100%;background:\(ink);mask:url('\(source)') center/contain no-repeat}</style>
        </head><body>
        <svg xmlns="http://www.w3.org/2000/svg" width="0" height="0" style="position:absolute" aria-hidden="true">
        <defs><filter id="glyph-weight" x="-10%" y="-10%" width="120%" height="120%" primitiveUnits="objectBoundingBox">
        <feMorphology in="SourceGraphic" operator="dilate" radius="\(weight.horizontalExpansion) \(weight.verticalExpansion)"/>
        </filter></defs></svg>
        <div id="weight"><div id="glyph"></div></div></body></html>
        """
    }
}

private final class SVGRootValidator: NSObject, XMLParserDelegate {
    private var sawRoot = false
    var isSVG = false

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String]) {
        guard !sawRoot else { return }
        sawRoot = true
        isSVG = elementName == "svg" && attributeDict["xmlns"] == "http://www.w3.org/2000/svg"
    }
}

/// WebKit's public SVG engine handles WaniKani's CSS classes and clip paths.
/// The document is noninteractive, has no JavaScript, and cannot load remote resources.
struct SubjectSVGArtwork: UIViewRepresentable {
    let data: Data
    let foregroundColor: Color
    var weight: SubjectArtworkWeight = .bold
    @Environment(\.self) private var environment

    func makeUIView(context: Context) -> WKWebView {
        Self.makeWebView()
    }

    private static let artworkDataStore = WKWebsiteDataStore.nonPersistent()

    static func makeWebView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = artworkDataStore
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func updateUIView(_ view: WKWebView, context: Context) {
        let resolved = foregroundColor.resolve(in: environment)
        let color = UIColor(red: CGFloat(resolved.red), green: CGFloat(resolved.green),
                            blue: CGFloat(resolved.blue), alpha: CGFloat(resolved.opacity))
        let html = SubjectSVGDocument.html(data: data, color: color, weight: weight)
        guard context.coordinator.html != html else { return }
        context.coordinator.html = html
        view.loadHTMLString(html, baseURL: nil)
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
    }

    final class Coordinator {
        var html: String?
    }
}
