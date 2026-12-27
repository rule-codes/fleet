#if Command
    import Path
    import Rule
    import Rule_Trap
    import Testing

    @testable import Rule_Command

    @Suite struct `Rule.Application.Traps Tests` {
        @Test func `a file on which the compiler aborts takes no other file of its module with it`() async throws {
            let root = "/tmp/rule traps \(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Rule.Application.Sweep.remove(root) }
            try Rule.Application.Compose.make("\(root)/Sources")
            try Rule.Application.Compose.make("\(root)/.build/traps/trees")
            try Rule.Application.Compose.write("", at: "\(root)/Package.swift")
            let aborting = """
                protocol Part<Value> {
                    associatedtype Value
                    func value() -> Value
                }

                func values<each V>(_ parts: repeat any Part<each V>) -> (repeat each V) {
                    (repeat (each parts).value())
                }
                """
            let sources = ["a", "b", "c"].map { "\(root)/Sources/\($0).swift" }
            try Rule.Application.Compose.write("func a() {}\n", at: sources[0])
            try Rule.Application.Compose.write(aborting, at: sources[1])
            try Rule.Application.Compose.write("func c() { a() }\n", at: sources[2])
            let list = "\(root)/.build/t.SwiftFileList"
            try Rule.Application.Compose.write(sources.map { $0.replacing(" ", with: "\\ ") }.joined(separator: "\n"), at: list)
            let invocation = Rule.Application.Traps.Invocation(
                module: "t",
                program: ["swiftc", "-module-name", "t", "@\(list)", "-dump-ast", "-dump-ast-format", "json"]
            )
            let read = try #require(
                try await Rule.Application.Traps.module(invocation, root: root, directory: "\(root)/.build/traps", again: false)
            )
            #expect(read.module.files.map(\.path.description) == ["Sources/a.swift", "Sources/c.swift"])
            #expect(read.unread == [sources[1]])
        }
    }
#endif
