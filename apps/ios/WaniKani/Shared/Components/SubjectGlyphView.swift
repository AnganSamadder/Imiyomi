import SwiftUI
import UIKit
import WaniKaniCore

struct SubjectGlyphView: View {
    let subject: SubjectSnapshot
    var font: Font = .title2.weight(.bold)
    /// Semantic by default for text, template artwork, placeholders and loading states.
    var foregroundColor: Color = WKColor.textPrimary

    var body: some View {
        Group {
            if let characters = subject.characters, !characters.isEmpty {
                Text(japanese: characters)
                    .font(font)
            } else if let imageURL = subject.preferredCharacterImageURL {
                SubjectCharacterArtwork(url: imageURL, foregroundColor: foregroundColor)
            } else {
                Text(japanese: subject.slug)
                    .font(font)
                    .minimumScaleFactor(0.6)
            }
        }
        .foregroundStyle(foregroundColor)
        .accessibilityHidden(true)
    }
}

private struct SubjectCharacterArtwork: View {
    let url: URL
    let foregroundColor: Color

    var body: some View {
        if let localImage {
            styled(Image(uiImage: localImage))
        } else if NetworkRequestPolicy.resolved(
            arguments: ProcessInfo.processInfo.arguments,
            environment: ProcessInfo.processInfo.environment
        ) == .denyAll {
            Image(systemName: "photo")
                .font(.title2.weight(.semibold))
        } else {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    styled(image)
                case .empty:
                    ProgressView()
                        .tint(foregroundColor)
                case .failure:
                    Image(systemName: "photo")
                        .font(.title2.weight(.semibold))
                @unknown default:
                    Image(systemName: "photo")
                }
            }
        }
    }

    private var localImage: UIImage? {
        guard url.isFileURL,
              let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    private func styled(_ image: Image) -> some View {
        image
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .foregroundStyle(foregroundColor)
    }
}
