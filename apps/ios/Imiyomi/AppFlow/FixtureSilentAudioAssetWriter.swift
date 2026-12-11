import Foundation

enum FixtureSilentAudioAssetError: Error, Equatable {
    case invalidFilename
    case writeFailed
    case nonRegularFile
    case unreadable
    case invalidContents
}

protocol FixtureSilentAudioAssetProviding {
    func url(filename: String) throws -> URL
}

/// Creates the local audio resource used to exercise fixture-only playback.
///
/// Fixture composition must fail before presenting a Play control when the
/// resource cannot be created or verified. Returning an unchecked file URL
/// would make a failed write look like a user-visible playback bug.
struct FixtureSilentAudioAssetWriter: FixtureSilentAudioAssetProviding {
    private static let header = Data([
        0x52, 0x49, 0x46, 0x46, 0xA4, 0xBB, 0x00, 0x00,
        0x57, 0x41, 0x56, 0x45, 0x66, 0x6D, 0x74, 0x20,
        0x10, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00,
        0x40, 0x1F, 0x00, 0x00, 0x80, 0x3E, 0x00, 0x00,
        0x02, 0x00, 0x10, 0x00, 0x64, 0x61, 0x74, 0x61,
        0x80, 0xBB, 0x00, 0x00
    ])
    private static let sampleByteCount = 48_000
    private let directory: URL
    private let fileManager: FileManager

    init(
        directory: URL = FileManager.default.temporaryDirectory,
        fileManager: FileManager = .default
    ) {
        self.directory = directory
        self.fileManager = fileManager
    }

    func url(filename: String = "wanikani-review-silence-3s.wav") throws -> URL {
        guard !filename.isEmpty,
              (filename as NSString).lastPathComponent == filename else {
            throw FixtureSilentAudioAssetError.invalidFilename
        }
        let url = directory.appendingPathComponent(filename, isDirectory: false)

        if (try? fileManager.destinationOfSymbolicLink(atPath: url.path)) != nil {
            throw FixtureSilentAudioAssetError.nonRegularFile
        }
        if !fileManager.fileExists(atPath: url.path) {
            // Three seconds of mono 16-bit PCM silence at 8 kHz keeps playback
            // state observable without permitting external fixture traffic.
            do {
                try Self.canonicalData.write(to: url, options: .atomic)
            } catch {
                throw FixtureSilentAudioAssetError.writeFailed
            }
        }

        try validateExistingAsset(at: url)
        return url
    }

    func validatesCanonicalAsset(at url: URL) -> Bool {
        guard url.deletingLastPathComponent().standardizedFileURL
            == directory.standardizedFileURL else {
            return false
        }
        do {
            try validateExistingAsset(at: url)
            return true
        } catch {
            return false
        }
    }

    private func validateExistingAsset(at url: URL) throws {
        if (try? fileManager.destinationOfSymbolicLink(atPath: url.path)) != nil {
            throw FixtureSilentAudioAssetError.nonRegularFile
        }
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try fileManager.attributesOfItem(atPath: url.path)
        } catch {
            throw FixtureSilentAudioAssetError.unreadable
        }
        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw FixtureSilentAudioAssetError.nonRegularFile
        }
        guard fileManager.isReadableFile(atPath: url.path) else {
            throw FixtureSilentAudioAssetError.unreadable
        }
        guard let data = try? Data(contentsOf: url),
              data == Self.canonicalData else {
            throw FixtureSilentAudioAssetError.invalidContents
        }
    }

    private static var canonicalData: Data {
        var data = header
        data.append(Data(repeating: 0, count: sampleByteCount))
        return data
    }
}
