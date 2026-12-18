#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

/// POSIX paths are byte sequences, including on filesystems that allow invalid UTF-8.
struct FilePath: CustomStringConvertible {
    let bytes: [UInt8]

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    init(_ string: String) {
        bytes = Array(string.utf8)
    }

    var description: String {
        // swiftlint:disable:next optional_data_string_conversion
        String(decoding: bytes, as: UTF8.self)
    }

    func withCString<T>(_ body: (UnsafePointer<CChar>) throws -> T) rethrows -> T {
        try (bytes.map { CChar(bitPattern: $0) } + [0]).withUnsafeBufferPointer {
            try body($0.baseAddress!)
        }
    }

    func appending(_ name: FilePath) -> FilePath {
        FilePath(bytes + (bytes.last == 47 ? [] : [47]) + name.bytes)
    }

    var parent: FilePath {
        // A trailing slash names the directory itself, not its parent.
        guard let end = bytes.lastIndex(where: { $0 != 47 }) else {
            return FilePath(bytes.isEmpty ? "." : "/")
        }
        guard let slash = bytes[...end].lastIndex(of: 47) else { return FilePath(".") }
        return FilePath(slash == 0 ? [47] : Array(bytes[..<slash]))
    }

    var fileExtension: FilePath? {
        guard let dot = bytes.lastIndex(of: 46), dot + 1 < bytes.count else { return nil }
        return FilePath(Array(bytes[(dot + 1)...]))
    }

    func metadata(followLinks: Bool = false) throws -> stat {
        var info = stat()
        try withCString { path in
            try check(followLinks ? stat(path, &info) : lstat(path, &info))
        }
        return info
    }

    func createDirectory(syncParent: (FilePath) throws -> Void = syncDirectory) throws {
        do {
            try withCString { try check(mkdir($0, 0o777)) }
        } catch let error as SystemError where error.code == ENOENT {
            try parent.createDirectory(syncParent: syncParent)
            try createDirectory(syncParent: syncParent)
            return
        } catch let error as SystemError where error.code == EEXIST {
            let info = try metadata(followLinks: true)
            guard info.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR) else { throw error }
            return
        }

        // Persist the entry in its containing directory before any move can
        // delete a source on another filesystem.
        let created = try? metadata()
        do {
            try syncParent(parent)
        } catch {
            // Roll back an empty directory we just created so a later retry
            // must synchronize its parent again. Never remove an occupied
            // directory or one that has been replaced.
            if let created, let current = try? metadata(), sameFile(current, created) {
                _ = withCString { rmdir($0) }
            }
            throw error
        }
    }

    func remove() throws {
        try withCString { try check(unlink($0)) }
    }
}

struct SystemError: Error, CustomStringConvertible {
    let code: Int32

    init(_ code: Int32 = errno) {
        self.code = code
    }

    var description: String {
        String(cString: strerror(code))
    }
}

func check(_ result: Int32) throws {
    if result == -1 { throw SystemError() }
}

func unsupported(_ error: SystemError) -> Bool {
    [EINVAL, ENOSYS, ENOTSUP, EOPNOTSUPP].contains(error.code)
}

func syncDirectory(_ directory: FilePath) throws {
    let descriptor = directory.withCString { open($0, O_RDONLY | O_DIRECTORY) }
    guard descriptor >= 0 else { throw SystemError() }
    defer { close(descriptor) }
    do {
        try check(fsync(descriptor))
    } catch let error as SystemError where unsupported(error) {}
}

func sameFile(_ first: stat, _ second: stat) -> Bool {
    first.st_dev == second.st_dev && first.st_ino == second.st_ino
}

/// Compare metadata that can detect writes and truncation. Reading a file can
/// change its access time, so access time is deliberately excluded.
func sameFileVersion(_ first: stat, _ second: stat) -> Bool {
    #if canImport(Darwin)
        let firstModified = first.st_mtimespec
        let secondModified = second.st_mtimespec
        let firstChanged = first.st_ctimespec
        let secondChanged = second.st_ctimespec
    #else
        let firstModified = first.st_mtim
        let secondModified = second.st_mtim
        let firstChanged = first.st_ctim
        let secondChanged = second.st_ctim
    #endif
    return first.st_size == second.st_size &&
        firstModified.tv_sec == secondModified.tv_sec &&
        firstModified.tv_nsec == secondModified.tv_nsec &&
        firstChanged.tv_sec == secondChanged.tv_sec &&
        firstChanged.tv_nsec == secondChanged.tv_nsec
}
