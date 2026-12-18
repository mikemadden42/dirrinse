public enum Command: Equatable {
    case help
    case run(source: [UInt8], destination: [UInt8])
    case usage(String)
}

public func parseArguments(_ arguments: [[UInt8]]) -> Command {
    var paths: [[UInt8]] = []
    var parsingOptions = true
    for argument in arguments {
        if parsingOptions {
            switch argument {
            case Array("-h".utf8), Array("--help".utf8):
                return .help
            case Array("--".utf8):
                parsingOptions = false
                continue
            case _ where argument.count > 1 && argument.first == 45:
                // swiftlint:disable:next optional_data_string_conversion
                return .usage("unknown option '\(String(decoding: argument, as: UTF8.self))'")
            default:
                break
            }
        }
        guard paths.count < 2 else { return .usage("too many arguments") }
        guard !argument.isEmpty else { return .usage("empty path argument") }
        paths.append(argument)
    }
    return .run(
        source: paths.first ?? Array(".".utf8),
        destination: paths.count == 2 ? paths[1] : Array("Documents".utf8)
    )
}

public let usage = """
Usage: dr [source_dir] [dest_base]

Organize regular files in source_dir into
<dest_base>/<extension>/ subdirectories.

  source_dir   directory to scan        (default ".")
  dest_base    base for extension dirs  (default "Documents")

Options:
  -h, --help   show this help and exit
"""
