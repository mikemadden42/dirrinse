@testable import DirrinseCore
import Foundation
import Testing
#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

struct DirectoryTests {
    @Test(arguments: ["/", "//"])
    func creatingNestedDirectoriesSyncsEachParent(separator: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let base = root.appendingPathComponent("out")
        let nested = base.appendingPathComponent("nested")
        let bucket = nested.appendingPathComponent("txt")
        let path = FilePath(root.path + separator + "out" + separator + "nested" + separator + "txt")
        var synced: [FilePath] = []

        try path.createDirectory { parent in
            try syncDirectory(parent)
            synced.append(parent)
        }

        #expect(FileManager.default.fileExists(atPath: bucket.path))
        let expected = [root, base, nested].map { FilePath($0.path) }
        #expect(synced.count == expected.count)
        for (actual, expected) in zip(synced, expected) {
            #expect(try sameFile(actual.metadata(followLinks: true), expected.metadata(followLinks: true)))
        }

        // An existing hierarchy can be reused without creating entries.
        try path.createDirectory { _ in throw SystemError(EIO) }
    }

    @Test func failedParentSyncRemovesUnsyncedDirectoryAndAllowsRetry() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let base = root.appendingPathComponent("out")
        let nested = base.appendingPathComponent("nested")
        let bucket = nested.appendingPathComponent("txt")
        let path = FilePath(bucket.path)
        var synced: [String] = []

        #expect(throws: SystemError.self) {
            try path.createDirectory { parent in
                synced.append(parent.description)
                if parent.description == base.path {
                    throw SystemError(EIO)
                }
                try syncDirectory(parent)
            }
        }
        #expect(synced == [root.path, base.path])
        #expect(FileManager.default.fileExists(atPath: base.path))
        #expect(!FileManager.default.fileExists(atPath: nested.path))
        #expect(!FileManager.default.fileExists(atPath: bucket.path))

        synced.removeAll()
        try path.createDirectory { parent in
            try syncDirectory(parent)
            synced.append(parent.description)
        }
        #expect(synced == [base.path, nested.path])
        #expect(FileManager.default.fileExists(atPath: bucket.path))
    }
}
