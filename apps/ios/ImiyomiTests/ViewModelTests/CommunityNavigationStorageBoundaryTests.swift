import Foundation
import Testing
@testable import WaniKani

@MainActor
struct CommunityNavigationStorageBoundaryTests {
    @Test
    func platformAliasAboveTrustedStorageDoesNotBlockSaveOrSignOutCleanup() throws {
        let workspace = try workspace()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let target = workspace.appendingPathComponent("platform", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        let alias = workspace.appendingPathComponent("platform-alias", isDirectory: true)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: target)
        let root = alias.appendingPathComponent("Application Support", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let directory = root.appendingPathComponent("navigation", isDirectory: true)
        let owner = CommunityNavigationStorageOwner(directoryURL: directory, trustedRootURL: root)
        let store = owner.store(scope: "synthetic-account")
        #expect(store.isDurable)
        #expect(store.saveData(Data("saved path".utf8)))
        try owner.clear()
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
        #expect(!store.isDurable)
        #expect(!store.saveData(Data("stale write".utf8)))
    }

    @Test
    func controlledSymlinkStillFailsClosedAndPreservesItsTarget() throws {
        let root = try workspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let target = root.appendingPathComponent("target", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        let retained = target.appendingPathComponent("retain.txt")
        let bytes = Data("unrelated bytes".utf8)
        try bytes.write(to: retained)
        let link = root.appendingPathComponent("link", isDirectory: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let owner = CommunityNavigationStorageOwner(
            directoryURL: link.appendingPathComponent("navigation"), trustedRootURL: root
        )
        #expect(!owner.store(scope: "synthetic-account").isDurable)
        #expect(throws: CommunityNavigationStorageOwner.StorageFailure.self) { try owner.clear() }
        #expect(try Data(contentsOf: retained) == bytes)
    }

    @Test(arguments: ["", "../outside", "../trusted-sibling/navigation"])
    func anchorItselfAndEscapingTargetsAreRejected(relativePath: String) throws {
        let workspace = try workspace()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let root = workspace.appendingPathComponent("trusted", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let directory = relativePath.isEmpty ? root : root.appendingPathComponent(relativePath)
        let owner = CommunityNavigationStorageOwner(directoryURL: directory, trustedRootURL: root)
        #expect(!owner.store(scope: "synthetic-account").isDurable)
        #expect(throws: CommunityNavigationStorageOwner.StorageFailure.self) { try owner.clear() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: workspace.path) == ["trusted"])
    }

    @Test
    func missingNamespaceClearsWithoutCreatingIt() throws {
        let root = try workspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent("missing", isDirectory: true)
        let owner = CommunityNavigationStorageOwner(directoryURL: directory, trustedRootURL: root)
        try owner.clear()
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test
    func failedCleanupPreservesUnknownFileAndRevokesOldWriters() throws {
        let root = try workspace()
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent("navigation", isDirectory: true)
        let owner = CommunityNavigationStorageOwner(directoryURL: directory, trustedRootURL: root)
        let store = owner.store(scope: "synthetic-account")
        let bytes = Data("saved path".utf8)
        #expect(store.saveData(bytes))
        let unrelated = directory.appendingPathComponent("retain.txt")
        try bytes.write(to: unrelated)
        #expect(throws: CommunityNavigationStorageOwner.StorageFailure.self) { try owner.clear() }
        #expect(try Data(contentsOf: unrelated) == bytes)
        #expect(!store.saveData(Data("stale write".utf8)))
        #expect(!store.removeData())
        #expect(!owner.store(scope: "synthetic-account").isDurable)
    }

    private func workspace() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("community-boundary-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }
}
