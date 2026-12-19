@testable import DirrinseCore
import Foundation
import Testing
#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

struct MoveTests {
    @Test func exclusiveMovePreservesExistingDestination() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("a.txt")
        let destination = directory.appendingPathComponent("b.txt")
        try Data("source".utf8).write(to: source)
        try Data("destination".utf8).write(to: destination)
        #expect(throws: SystemError.self) {
            try moveFile(FilePath(source.path), to: FilePath(destination.path))
        }
        #expect(try Data(contentsOf: source) == Data("source".utf8))
        #expect(try Data(contentsOf: destination) == Data("destination".utf8))
    }

    @Test func temporaryCopyMovesCompleteFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("a.txt")
        let destination = directory.appendingPathComponent("b.txt")
        let contents = Data(repeating: 42, count: 300_000)
        try contents.write(to: source)
        try copyThenDelete(FilePath(source.path), to: FilePath(destination.path))
        #expect(!FileManager.default.fileExists(atPath: source.path))
        #expect(try Data(contentsOf: destination) == contents)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["b.txt"])
    }

    @Test(arguments: [EPERM, ENOTSUP])
    func unsupportedPermissionsDoNotPreventCopy(code: Int32) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("a.txt")
        let destination = directory.appendingPathComponent("b.txt")
        let contents = Data("contents".utf8)
        try contents.write(to: source)

        // Simulate a filesystem such as Linux vfat that refuses chmod.
        try copyThenDelete(FilePath(source.path), to: FilePath(destination.path), setMode: { _, _ in
            errno = code
            return -1
        })
        #expect(!FileManager.default.fileExists(atPath: source.path))
        #expect(try Data(contentsOf: destination) == contents)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["b.txt"])
    }

    @Test func permissionErrorsOtherThanUnsupportedFailTheCopy() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("a.txt")
        let destination = directory.appendingPathComponent("b.txt")
        let contents = Data("contents".utf8)
        try contents.write(to: source)

        #expect(throws: SystemError.self) {
            try copyThenDelete(FilePath(source.path), to: FilePath(destination.path), setMode: { _, _ in
                errno = EIO
                return -1
            })
        }
        #expect(try Data(contentsOf: source) == contents)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["a.txt"])
    }

    @Test(arguments: [false, true])
    func modifiedSourceIsPreserved(append: Bool) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("a.txt")
        let destination = directory.appendingPathComponent("b.txt")
        let original = Data("original".utf8)
        let modification = Data("modified".utf8)
        try original.write(to: source)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_000_000)],
            ofItemAtPath: source.path
        )

        #expect(throws: SourceChangedError.self) {
            try copyThenDelete(FilePath(source.path), to: FilePath(destination.path)) { input, output in
                try copyContents(input: input, output: output)
                // Change the same inode after its original bytes have been copied.
                let writer = try FileHandle(forWritingTo: source)
                defer { try? writer.close() }
                if append {
                    try writer.seekToEnd()
                }
                try writer.write(contentsOf: modification)
                try writer.synchronize()
            }
        }
        #expect(try Data(contentsOf: source) == (append ? original + modification : modification))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["a.txt"])
    }

    @Test func replacedSourceKeepsBothFiles() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("a.txt")
        let destination = directory.appendingPathComponent("b.txt")
        let original = Data("original".utf8)
        let replacement = Data("replacement".utf8)
        try original.write(to: source)

        #expect(throws: SourceChangedError.self) {
            try copyThenDelete(FilePath(source.path), to: FilePath(destination.path)) { input, output in
                try copyContents(input: input, output: output)
                try replacement.write(to: source, options: .atomic)
            }
        }
        #expect(try Data(contentsOf: source) == replacement)
        #expect(try Data(contentsOf: destination) == original)
        #expect(try Set(FileManager.default.contentsOfDirectory(atPath: directory.path)) == ["a.txt", "b.txt"])
    }
}
