import SwiftUI
import UIKit
import WebKit
import XCTest
import WaniKaniCore
@testable import WaniKani

@MainActor
final class SubjectArtworkTests: XCTestCase {
    // CSS variables, clipping and transparency, as used by Pope's public glyph.
    private let svg = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
    <defs><clipPath id="clip"><path d="M20 20h60v60H20z"/></clipPath>
    <style>.line{fill:none;stroke:var(--color-text, #000);stroke-width:10}</style></defs>
    <path d="M0 50h100" class="line" clip-path="url(#clip)"/>
    </svg>
    """

    func test_loaderAcceptsExtensionlessSVGAndLegacyPNG() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let svgData = Data(svg.utf8)
        try svgData.write(to: url)
        let loadedSVG = try await SubjectArtworkLoader.load(url: url)
        XCTAssertEqual(loadedSVG, svgData)
        let png = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10))
            .image { context in context.fill(CGRect(x: 0, y: 0, width: 10, height: 10)) }.pngData())
        try png.write(to: url)
        let loadedPNG = try await SubjectArtworkLoader.load(url: url)
        XCTAssertEqual(loadedPNG, png)
    }

    func test_loaderRejectsCorruptDataAndCanRetryAfterRepair() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        for invalid in ["not an image", "<html></html>", "<svg xmlns=\"http://www.w3.org/2000/svg\">"] {
            try Data(invalid.utf8).write(to: url)
            do {
                _ = try await SubjectArtworkLoader.load(url: url)
                XCTFail("Corrupt artwork should fail decoding")
            } catch {
                XCTAssertEqual((error as? URLError)?.code, .cannotDecodeContentData)
            }
        }
        try Data(svg.utf8).write(to: url)
        _ = try await SubjectArtworkLoader.load(url: url)
    }

    func test_fixturePolicyRejectsExternalArtworkBeforeTransport() async {
        do {
            _ = try await SubjectArtworkLoader.load(url: URL(string: "https://example.invalid/glyph")!)
            XCTFail("Fixture artwork must never use external transport")
        } catch {
            XCTAssertEqual((error as? URLError)?.code, .notConnectedToInternet)
        }
    }

    func test_sharedGlyphRendersSVGClippingAndInkAcrossAppearancesAndLargerText() async throws {
        let url = temporaryURL()
        try Data(svg.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        for scheme in [ColorScheme.light, .dark] {
            for size in [DynamicTypeSize.large, .accessibility3] {
                let subject = makeSubject(url: url)
                let host = UIHostingController(rootView:
                    SubjectGlyphView(subject: subject)
                        .frame(width: 100, height: 100)
                        .environment(\.colorScheme, scheme)
                        .dynamicTypeSize(size))
                let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
                let window = UIWindow(windowScene: scene)
                window.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
                window.rootViewController = host
                window.makeKeyAndVisible()
                defer { window.isHidden = true; window.rootViewController = nil }
                let webView = try await waitForArtwork(in: host.view)
                XCTAssertFalse(webView.configuration.defaultWebpagePreferences.allowsContentJavaScript)
                XCTAssertFalse(webView.configuration.websiteDataStore.isPersistent)
                let configuration = WKSnapshotConfiguration()
                configuration.afterScreenUpdates = true
                var image = try await webView.takeSnapshot(configuration: configuration)
                // Document navigation can finish before WebKit composites its data-URL mask.
                for _ in 0..<40 {
                    if try pixel(image, x: 0.5, y: 0.5).alpha > 240 { break }
                    try await Task.sleep(for: .milliseconds(50))
                    image = try await webView.takeSnapshot(configuration: configuration)
                }
                let attachment = XCTAttachment(image: image)
                attachment.name = "SVG glyph \(scheme) \(size)"
                attachment.lifetime = .keepAlways
                add(attachment)
                let center = try pixel(image, x: 0.5, y: 0.5)
                let clipped = try pixel(image, x: 0.1, y: 0.5)
                XCTAssertGreaterThan(center.alpha, 240)
                XCTAssertLessThan(clipped.alpha, 10, "SVG clip paths must trim the stroke")
                if scheme == .dark { XCTAssertGreaterThan(center.red, 180) }
                else { XCTAssertLessThan(center.red, 100) }
            }
        }
    }

    func test_artworkUsesTheSameFontMetricsAsUnicodeAcrossDisplaySizes() async throws {
        let url = temporaryURL()
        try Data(svg.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        for pointSize in [24.0, 64.0] {
            let font = Font.system(size: pointSize, weight: .bold)
            let reference = try XCTUnwrap(ImageRenderer(content: Text(japanese: "字").font(font)).uiImage)
            let host = UIHostingController(rootView:
                SubjectGlyphView(subject: makeSubject(url: url), font: font)
                    .frame(width: 180, height: 160))
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
            window.rootViewController = host
            window.makeKeyAndVisible()
            defer { window.isHidden = true; window.rootViewController = nil }
            let webView = try await waitForArtwork(in: host.view)
            XCTAssertEqual(webView.bounds.width / SubjectArtworkMetrics.canvasScale, reference.size.width, accuracy: 1)
            XCTAssertEqual(webView.bounds.height / SubjectArtworkMetrics.canvasScale, reference.size.width, accuracy: 1,
                           "The padded rendering canvas must retain the character's em size")
        }
    }

    func test_svgBoldWeightAddsInkWithoutChangingCanvasOrClipping() async throws {
        var ink: [Int] = []
        for weight in [SubjectArtworkWeight.regular, .bold] {
            let host = UIHostingController(rootView:
                SubjectSVGArtwork(data: Data(svg.utf8), foregroundColor: .white, weight: weight)
                    .frame(width: 100, height: 100))
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
            window.rootViewController = host
            window.makeKeyAndVisible()
            defer { window.isHidden = true; window.rootViewController = nil }
            let web = try await waitForArtwork(in: host.view)
            var image = try await web.takeSnapshot(configuration: nil)
            for _ in 0..<40 {
                if try pixel(image, x: 0.5, y: 0.5).alpha > 240 { break }
                try await Task.sleep(for: .milliseconds(50))
                image = try await web.takeSnapshot(configuration: nil)
            }
            XCTAssertEqual(web.bounds.size, CGSize(width: 100, height: 100))
            XCTAssertLessThan(try pixel(image, x: 0.1, y: 0.5).alpha, 10)
            ink.append(try centerStrokePixels(image))
        }
        XCTAssertGreaterThan(Double(ink[1]), Double(ink[0]) * 1.2,
                             "Image radicals must receive the same bold treatment as text")
    }

    func test_rasterArtworkUsesFontMetricsAndTheSameBoldTreatment() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let raster = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 100)).image { context in
            context.fill(CGRect(x: 20, y: 45, width: 60, height: 10))
        }
        try XCTUnwrap(raster.pngData()).write(to: url)
        let font = Font.system(size: 64, weight: .bold)
        let referenceRenderer = ImageRenderer(content: Text(japanese: "字").font(font))
        referenceRenderer.scale = 3
        let reference = try XCTUnwrap(referenceRenderer.uiImage)
        var ink: [Int] = []
        for weight in [SubjectArtworkWeight.regular, .bold] {
            let renderer = ImageRenderer(content: SubjectGlyphView(
                subject: makeSubject(url: url), font: font, foregroundColor: .white, artworkWeight: weight))
            renderer.scale = 3
            let image = try XCTUnwrap(renderer.uiImage)
            XCTAssertEqual(image.size, reference.size)
            ink.append(try centerStrokePixels(image))
        }
        XCTAssertGreaterThan(ink[1], ink[0])
    }

    func test_publicArtworkPreservesCountersBlankSpaceAndEdges() async throws {
        for fixture in UITestDashboardFixture.radicalArtworkFixtures {
            let host = UIHostingController(rootView:
                SubjectSVGArtwork(data: Data(fixture.svg.utf8), foregroundColor: .white)
                    .frame(width: 108, height: 108))
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 160, height: 160)
            window.rootViewController = host
            window.makeKeyAndVisible()
            defer { window.isHidden = true; window.rootViewController = nil }
            let web = try await waitForArtwork(in: host.view)
            var image = try await web.takeSnapshot(configuration: nil)
            for _ in 0..<40 {
                if try centerStrokePixels(image) > 0 { break }
                try await Task.sleep(for: .milliseconds(50))
                image = try await web.takeSnapshot(configuration: nil)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "Public artwork — \(fixture.name)"
            attachment.lifetime = .keepAlways
            add(attachment)
            for fraction in stride(from: 0.05, through: 0.95, by: 0.05) {
                XCTAssertLessThan(try pixel(image, x: 0, y: fraction).alpha, 10, fixture.name)
                XCTAssertLessThan(try pixel(image, x: 0.999, y: fraction).alpha, 10, fixture.name)
            }
            if fixture.slug == "pope" {
                // At this column, the crossbar and four box bars must remain
                // separate. Detect their actual positions instead of assuming
                // a CSS-to-snapshot pixel mapping.
                let height = try XCTUnwrap(image.cgImage).height
                var runs: [Range<Int>] = []
                var start: Int?
                for row in 0...height {
                    let opaque = row < height
                        ? try pixel(image, x: 0.30, y: (Double(row) + 0.5) / Double(height)).alpha > 240
                        : false
                    if opaque, start == nil { start = row }
                    if !opaque, let first = start { runs.append(first..<row); start = nil }
                }
                XCTAssertEqual(runs.count, 5, "The cross/body gap and three counters must remain open")
                for pair in zip(runs, runs.dropFirst()) {
                    XCTAssertGreaterThan(pair.1.lowerBound - pair.0.upperBound, height / 50)
                }
            }
            if fixture.slug == "kick" || fixture.slug == "rib-cage" {
                XCTAssertLessThan(try pixel(image, x: 0.5, y: 0.9).alpha, 10,
                                  "Intentional lower whitespace must remain")
            }
        }
    }

    func test_nativeArtworkComparisonAtCompactReviewAndDetailSizes() async throws {
        let fixtures = UITestDashboardFixture.radicalArtworkFixtures
        let urls = try fixtures.map { fixture -> URL in
            let url = temporaryURL()
            try Data(fixture.svg.utf8).write(to: url)
            return url
        }
        defer { for url in urls { try? FileManager.default.removeItem(at: url) } }
        for pointSize in [22.0, 34.0, 64.0] {
            let root = VStack(spacing: 12) {
                ForEach(Array(fixtures.enumerated()), id: \.element.slug) { index, fixture in
                    HStack(spacing: 0) {
                        Text(fixture.name).font(.system(size: 14)).frame(width: 90, alignment: .leading)
                        SubjectGlyphView(subject: self.makeSubject(url: urls[index]),
                                         font: .system(size: pointSize, weight: .bold), foregroundColor: .white)
                            .frame(width: 100, height: 100).background(Color.blue)
                        Text(japanese: ["音", "九", "大", "生", "冂"][index])
                            .font(.system(size: pointSize, weight: .bold))
                            .frame(width: 100, height: 100).background(Color.blue)
                    }
                }
            }.padding(16).foregroundStyle(.white).background(Color.black)
            let host = UIHostingController(rootView: root)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 340, height: 610)
            window.rootViewController = host
            window.makeKeyAndVisible()
            defer { window.isHidden = true; window.rootViewController = nil }
            _ = try await waitForArtwork(in: host.view)
            var ready = false
            for _ in 0..<40 {
                let webs = allWebViews(in: host.view)
                if webs.count == fixtures.count {
                    ready = true
                    for web in webs {
                        let snapshot = try await web.takeSnapshot(configuration: nil)
                        if try centerStrokePixels(snapshot) == 0 { ready = false }
                    }
                    if ready { break }
                }
                try await Task.sleep(for: .milliseconds(50))
            }
            XCTAssertTrue(ready, "Every artwork must finish rendering")
            let capture = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: capture)
            attachment.name = "Native optical comparison \(Int(pointSize))pt"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    private func allWebViews(in view: UIView) -> [WKWebView] {
        (view as? WKWebView).map { [$0] } ?? view.subviews.flatMap(allWebViews)
    }

    private func centerStrokePixels(_ image: UIImage) throws -> Int {
        let cg = try XCTUnwrap(image.cgImage)
        return try (0..<cg.height).filter { row in
            try pixel(image, x: 0.5, y: (Double(row) + 0.5) / Double(cg.height)).alpha > 240
        }.count
    }

    func test_reviewHeroDoesNotRevealImageRadicalMeaningOrMissingArtworkSlug() throws {
        for images in [true, false] {
            let url = temporaryURL()
            let png = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
                context.fill(CGRect(x: 12, y: 12, width: 40, height: 40))
            }
            try XCTUnwrap(png.pngData()).write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            var captures: [Data] = []
            for answer in ["pope", "another-secret-answer"] {
                let subject = makeSubject(url: images ? url : nil, slug: answer)
                let renderer = ImageRenderer(content: AppHeroHeader(
                    title: answer, subtitle: "Radical Meaning", tint: WKColor.radical,
                    trailingText: "12 questions left", subject: subject)
                    .frame(width: 350).environment(\.colorScheme, .dark))
                captures.append(try XCTUnwrap(renderer.uiImage?.pngData()))
            }
            XCTAssertEqual(captures[0], captures[1], "The unanswered header must not contain the meaning")
        }
    }

    func test_reviewImageGlyphPreservesExistingHeaderHeightAcrossTextSizes() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
            context.fill(CGRect(x: 12, y: 12, width: 40, height: 40))
        }
        try XCTUnwrap(image.pngData()).write(to: url)
        for size in [DynamicTypeSize.large, .accessibility3] {
            func render(subject: SubjectSnapshot?) throws -> UIImage {
                let renderer = ImageRenderer(content: AppHeroHeader(
                    title: "言", subtitle: "Radical Meaning", tint: WKColor.radical,
                    trailingText: "12 questions left", subject: subject)
                    .frame(width: 350).environment(\.colorScheme, .dark).dynamicTypeSize(size))
                return try XCTUnwrap(renderer.uiImage)
            }
            let existing = try render(subject: nil)
            for imageURL in [url, nil] as [URL?] {
                let artwork = try render(subject: makeSubject(url: imageURL))
                XCTAssertEqual(artwork.size.height, existing.size.height,
                               "Artwork and missing-artwork states must preserve the existing header layout")
            }
        }
    }

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    private func makeSubject(url: URL?, slug: String = "pope") -> SubjectSnapshot {
        SubjectSnapshot(id: 1, object: "radical", characters: nil,
                        characterImages: url.map { [CharacterImage(url: $0.absoluteString,
                                                                  contentType: "image/svg+xml")] } ?? [],
                        slug: slug, level: 10, meanings: [], readings: [])
    }

    private func waitForArtwork(in view: UIView) async throws -> WKWebView {
        func find(_ view: UIView) -> WKWebView? {
            if let web = view as? WKWebView { return web }
            return view.subviews.lazy.compactMap { find($0) }.first
        }
        for _ in 0..<200 {
            view.layoutIfNeeded()
            if let web = find(view), !web.isLoading, web.estimatedProgress >= 1 { return web }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("SVG web view did not finish loading within 10 seconds: found=\(find(view) != nil), progress=\(find(view)?.estimatedProgress ?? -1), loading=\(find(view)?.isLoading ?? false)")
        throw URLError(.timedOut)
    }

    private func pixel(_ image: UIImage, x: Double, y: Double) throws -> (red: UInt8, alpha: UInt8) {
        let cg = try XCTUnwrap(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: cg.width, height: cg.height,
            bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        let offset = (Int(Double(cg.height) * y) * cg.width + Int(Double(cg.width) * x)) * 4
        return (bytes[offset], bytes[offset + 3])
    }
}
