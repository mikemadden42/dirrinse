#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif
import Foundation

public func report(_ message: String) {
    try? FileHandle.standardError.write(contentsOf: Data("dr: \(message)\n".utf8))
}

public func writeOutput(_ message: String) -> Bool {
    writeOutput(Array(message.utf8))
}

private func writeOutput(_ message: [UInt8]) -> Bool {
    do {
        try FileHandle.standardOutput.write(contentsOf: Data(message + [10]))
        return true
    } catch {
        report("error writing to stdout")
        return false
    }
}

private func snapshot(_ directory: FilePath) throws -> [FilePath] {
    guard let handle = directory.withCString({ opendir($0) }) else {
        throw MoveError(description: "cannot open '\(directory)': \(SystemError())")
    }
    defer { closedir(handle) }
    var names: [FilePath] = []
    while true {
        errno = 0
        guard let entry = readdir(handle) else {
            if errno != 0 {
                throw MoveError(description: "error reading '\(directory)': \(SystemError())")
            }
            return names.sorted { $0.bytes.lexicographicallyPrecedes($1.bytes) }
        }
        let name = withUnsafeBytes(of: &entry.pointee.d_name) {
            FilePath(Array($0.prefix { $0 != 0 }))
        }
        names.append(name)
    }
}

public func rinse(source: [UInt8], destination: [UInt8]) -> Bool {
    let source = FilePath(source)
    let destination = FilePath(destination)
    let names: [FilePath]
    do {
        names = try snapshot(source)
    } catch {
        report(String(describing: error))
        return false
    }

    var succeeded = true
    var outputSucceeded = true
    for name in names {
        do {
            if let message = try process(name, source: source, destination: destination), outputSucceeded {
                outputSucceeded = writeOutput(message)
            }
        } catch {
            report(String(describing: error))
            succeeded = false
        }
    }
    return succeeded && outputSucceeded
}

private struct MoveError: Error, CustomStringConvertible {
    let description: String
}

private func process(_ name: FilePath, source: FilePath, destination: FilePath) throws -> [UInt8]? {
    guard name.bytes.first != 46, let ext = name.fileExtension else { return nil }
    let input = source.appending(name)
    let info: stat
    do {
        info = try input.metadata()
    } catch let error as SystemError where error.code == ENOENT {
        // The entry was removed after the directory was read.
        return nil
    } catch {
        throw MoveError(description: "cannot access '\(input)': \(error)")
    }
    guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else { return nil }

    let bucket = destination.appending(ext)
    let output = bucket.appending(name)
    let exists = Array("File ".utf8) + name.bytes + Array(" already exists in ".utf8) + bucket.bytes
    do {
        try bucket.createDirectory()
    } catch {
        throw MoveError(description: "cannot create '\(bucket)': \(error)")
    }

    do {
        _ = try output.metadata()
        return exists
    } catch let error as SystemError where error.code == ENOENT {
        // The exclusive move below handles a destination created after this check.
    } catch {
        throw MoveError(description: "cannot access '\(output)': \(error)")
    }

    do {
        try moveFile(input, to: output)
        return Array("Moved ".utf8) + name.bytes + Array(" to ".utf8) + bucket.bytes
    } catch let error as SystemError where error.code == EEXIST {
        return exists
    } catch {
        throw MoveError(description: "cannot move '\(input)' to '\(output)': \(error)")
    }
}
