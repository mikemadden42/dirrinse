import DirrinsePOSIX
import Foundation
#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

func moveFile(_ source: FilePath, to destination: FilePath) throws {
    do {
        try renameExclusively(source, to: destination)
    } catch let error as SystemError where error.code == EXDEV {
        try source.parent.withCString { try check(access($0, W_OK | X_OK)) }
        try copyThenDelete(source, to: destination)
    }
}

func renameExclusively(_ source: FilePath, to destination: FilePath) throws {
    do {
        try source.withCString { src in
            try destination.withCString { dst in
                try check(dr_rename_exclusive(src, dst))
            }
        }
        return
    } catch let error as SystemError where unsupported(error) {}

    // Hard links provide an atomic collision check when exclusive rename
    // is unavailable.
    try source.withCString { src in
        try destination.withCString { dst in
            do {
                try check(link(src, dst))
            } catch let error as SystemError where [EPERM, EMLINK, ENOTSUP, EOPNOTSUPP].contains(error.code) {
                // FAT/exFAT do not support hard links. Match extmv's fallback.
                do {
                    _ = try destination.metadata()
                    throw SystemError(EEXIST)
                } catch let missing as SystemError where missing.code == ENOENT {
                    try check(rename(src, dst))
                    return
                }
            }
            do {
                try source.remove()
            } catch {
                try? destination.remove()
                throw error
            }
        }
    }
}

struct SourceChangedError: Error, CustomStringConvertible {
    var description: String { "source changed during move" }
}

func copyThenDelete(
    _ source: FilePath,
    to destination: FilePath,
    copy: (Int32, Int32) throws -> Void = copyContents,
    setMode: (Int32, mode_t) -> Int32 = fchmod
) throws {
    let input = source.withCString { open($0, O_RDONLY | O_NOFOLLOW | O_NONBLOCK) }
    guard input >= 0 else { throw SystemError() }
    defer { close(input) }

    var original = stat()
    try check(fstat(input, &original))
    guard original.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else { throw SystemError(EINVAL) }

    let directory = destination.parent
    // A unique name avoids collisions with temporary files from earlier runs.
    let temporary = directory.appending(FilePath(".dr-\(UUID().uuidString).tmp"))
    let output = temporary.withCString { open($0, O_WRONLY | O_CREAT | O_EXCL, 0o600) }
    guard output >= 0 else { throw SystemError() }
    defer { try? temporary.remove() }

    let placed = try writeCopy(input: input, output: output, original: original, copy: copy, setMode: setMode)
    // If the source path has been replaced or removed, keep the completed copy:
    // it may be the only surviving copy of the original file.
    if let current = try? source.metadata(), sameFile(current, original) {
        guard sameFileVersion(current, original) else { throw SourceChangedError() }
    }
    try renameExclusively(temporary, to: destination)

    do {
        try syncDirectory(directory)
    } catch {
        removeIfSame(destination, placed)
        throw error
    }

    guard let current = try? source.metadata(), sameFile(current, original) else {
        throw SourceChangedError()
    }
    guard sameFileVersion(current, original) else {
        removeIfSame(destination, placed)
        throw SourceChangedError()
    }
    do {
        try source.remove()
    } catch {
        if let current = try? source.metadata(), sameFile(current, original) {
            removeIfSame(destination, placed)
        }
        throw error
    }
}

private func writeCopy(
    input: Int32,
    output: Int32,
    original: stat,
    copy: (Int32, Int32) throws -> Void,
    setMode: (Int32, mode_t) -> Int32
) throws -> stat {
    var closed = false
    defer { if !closed { close(output) } }
    do {
        try check(setMode(output, original.st_mode & 0o777))
    } catch let error as SystemError where error.code == EPERM || unsupported(error) {
        // Filesystems without permission bits, such as Linux vfat mounted
        // without "quiet" and some network filesystems, refuse chmod.
        // Permission bits are preserved only where supported.
    }
    try copy(input, output)
    #if canImport(Darwin)
        let times = [original.st_atimespec, original.st_mtimespec]
    #else
        let times = [original.st_atim, original.st_mtim]
    #endif
    _ = times.withUnsafeBufferPointer { futimens(output, $0.baseAddress) }
    try check(fsync(output))
    var info = stat()
    try check(fstat(output, &info))
    let result = close(output)
    closed = true
    try check(result)
    return info
}

func copyContents(input: Int32, output: Int32) throws {
    var buffer = [UInt8](repeating: 0, count: 128 * 1024)
    while true {
        let count = buffer.withUnsafeMutableBytes { read(input, $0.baseAddress, $0.count) }
        if count == 0 { return }
        if count < 0 {
            if errno == EINTR { continue }
            throw SystemError()
        }
        try buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset < count {
                let written = write(output, bytes.baseAddress! + offset, count - offset)
                if written < 0 {
                    if errno == EINTR { continue }
                    throw SystemError()
                }
                guard written > 0 else { throw SystemError(EIO) }
                offset += written
            }
        }
    }
}

private func removeIfSame(_ path: FilePath, _ info: stat) {
    if let current = try? path.metadata(), sameFile(current, info) {
        try? path.remove()
    }
}
