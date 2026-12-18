@testable import DirrinseCore
import Foundation
import Testing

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
}
