import Darwin
import Foundation

protocol OfflineReferenceFiles: Sendable {
    func read(_ name: String) throws -> Data?
    func write(_ name: String, data: Data) throws
    func remove(_ name: String) throws
    func payloadFilenames() throws -> [String]
}

extension OfflineReferenceFiles {
    func payloadFilenames() throws -> [String] { [] }
}

struct LocalOfflineReferenceFiles: OfflineReferenceFiles {
    let directory: URL

    private func url(_ name: String) throws -> URL {
        guard !name.isEmpty,
            name.utf8.allSatisfy({
                (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 46
            }), !name.hasPrefix(".")
        else { throw OfflineReferenceError.corrupt }
        return directory.appendingPathComponent(name, isDirectory: false)
    }

    private func checkDirectory() throws {
        if let type = try? FileManager.default.attributesOfItem(atPath: directory.path)[.type] {
            guard type as? FileAttributeType == .typeDirectory else { throw OfflineReferenceError.corrupt }
        }
    }

    func read(_ name: String) throws -> Data? {
        try checkDirectory()
        let file = try url(name)
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                let size = attributes[.size] as? NSNumber, size.intValue <= 64 * 1024 * 1024
            else {
                throw OfflineReferenceError.corrupt
            }
            return try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
    }

    func write(_ name: String, data: Data) throws {
        try checkDirectory()
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        var directory = directory
        var resources = URLResourceValues()
        resources.isExcludedFromBackup = true
        try directory.setResourceValues(resources)
        let file = try url(name)
        #if os(iOS)
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
            try data.write(to: file, options: .atomic)
        #endif
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.synchronize()
        let descriptor = open(directory.path, O_RDONLY)
        guard descriptor >= 0 else { throw OfflineReferenceError.storageVerificationFailed }
        defer { close(descriptor) }
        guard fsync(descriptor) == 0 else { throw OfflineReferenceError.storageVerificationFailed }
    }

    func payloadFilenames() throws -> [String] {
        try checkDirectory()
        let suffix = ".reference.json"
        return try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { name in
            name.hasSuffix(suffix) && UUID(uuidString: String(name.dropLast(suffix.count))) != nil
        }
    }

    func remove(_ name: String) throws {
        try checkDirectory()
        let file = try url(name)
        if try read(name) != nil { try FileManager.default.removeItem(at: file) }
    }
}
