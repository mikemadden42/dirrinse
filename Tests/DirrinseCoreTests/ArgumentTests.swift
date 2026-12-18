import DirrinseCore
import Testing

struct ArgumentTests {
    private func parse(_ arguments: [String]) -> Command {
        parseArguments(arguments.map { Array($0.utf8) })
    }

    @Test func defaults() {
        #expect(parse([]) == .run(source: Array(".".utf8), destination: Array("Documents".utf8)))
    }

    @Test func explicitPaths() {
        #expect(parse(["source", "out"]) == .run(source: Array("source".utf8), destination: Array("out".utf8)))
        #expect(parse(["--", "-h"]) == .run(source: Array("-h".utf8), destination: Array("Documents".utf8)))
    }

    @Test func firstDecisiveArgumentWins() {
        #expect(parse(["-h", "a", "b", "c"]) == .help)
        #expect(parse(["a", "b", "c", "-h"]) == .usage("too many arguments"))
        #expect(parse(["--bogus", "-h"]) == .usage("unknown option '--bogus'"))
        #expect(parse([".", ""]) == .usage("empty path argument"))
    }
}
