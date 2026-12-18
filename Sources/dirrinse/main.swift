import DirrinseCore
import Foundation
#if canImport(Darwin)
    import Darwin
#else
    import Glibc
#endif

// A broken output pipe must not interrupt a directory halfway through a run.
signal(SIGPIPE, SIG_IGN)
let arguments = (1 ..< Int(CommandLine.argc)).map { index in
    Array(UnsafeBufferPointer(
        start: UnsafeRawPointer(CommandLine.unsafeArgv[index]!).assumingMemoryBound(to: UInt8.self),
        count: strlen(CommandLine.unsafeArgv[index]!)
    ))
}

switch parseArguments(arguments) {
case .help:
    exit(writeOutput(usage) ? 0 : 1)
case let .usage(message):
    report(message)
    try? FileHandle.standardError.write(contentsOf: Data("\(usage)\n".utf8))
    exit(1)
case let .run(source, destination):
    exit(rinse(source: source, destination: destination) ? 0 : 1)
}
