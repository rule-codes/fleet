#if Command && !os(Windows)
    import Command
    import File_System
    import Process_Current
    import Rule
    import Rule_Composition
    import Testing

    @testable import Rule_Command

    extension Rule.Application {
        final class Stage: Sendable {
            let root: Swift.String

            init() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-stage", key: "", suffix: "")
                let folder = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-stage-"))"
                try Rule.Application.Compose.make("\(folder)/bin")
                root = "\(try Rule.Application.Rename.resolved(folder))"
                try write("", to: "calls")
            }

            deinit { Rule.Application.Sweep.remove(root) }
        }
    }

    extension Rule.Application.Stage {
        typealias Ended = (out: Swift.String, err: Swift.String)

        func write(_ text: Swift.String, to file: Swift.String) throws {
            let path = "\(root)/\(file)"
            let end = try #require(path.lastIndex(of: "/"))
            try Rule.Application.Compose.make(Swift.String(path[..<end]))
            try Rule.Application.Compose.write(text, at: path)
        }

        func text(_ file: Swift.String) throws -> Swift.String {
            try Rule::Rule.Composition.text(at: Rule.Application.Compose.path("\(root)/\(file)"))
        }

        func exists(_ file: Swift.String) throws -> Swift.Bool {
            File.System.Stat.exists(at: try Rule.Application.Compose.path("\(root)/\(file)"))
        }

        func tool(_ name: Swift.String, _ body: Swift.String) throws {
            try write("#!/bin/sh\necho \"\(name) $(echo $*)\" >> '\(root)/calls'\n\(body)\n", to: "bin/\(name).sh")
        }

        func program(_ text: Swift.String, at file: Swift.String) async throws {
            try write(text, to: "\(file).sh")
            let made = try await Rule.Application.Sweep.Lint.run(["sh", "-c", "cp \"$1.sh\" \"$1\" && chmod +x \"$1\"", "sh", "\(root)/\(file)"])
            guard made.code == 0 else { throw Rule.Error.process(made.err) }
        }

        var calls: [Swift.String] {
            get throws { try text("calls").split(separator: "\n").map(Swift.String.init) }
        }

        static let install = "for file in *.sh; do [ -e \"$file\" ] || continue; cp \"$file\" \"${file%.sh}\"; chmod +x \"${file%.sh}\"; done"

        func run(
            _ arguments: Swift.String...,
            exit code: Swift.Int32 = 0,
            in folder: Swift.String = "",
            environment: [Swift.String: Swift.String] = [:],
            sourceLocation: SourceLocation = #_sourceLocation
        ) async throws -> Ended {
            try await run(arguments, exit: code, in: folder, environment: environment, sourceLocation: sourceLocation)
        }

        func run(
            _ arguments: [Swift.String],
            exit code: Swift.Int32 = 0,
            in folder: Swift.String = "",
            environment: [Swift.String: Swift.String] = [:],
            sourceLocation: SourceLocation = #_sourceLocation
        ) async throws -> Ended {
            let (root, stated) = (root, environment)
            let directory = "\(root)/\(folder)"
            try Rule.Application.Compose.make(directory)
            let result = await #expect(
                processExitsWith: .exitCode(code),
                observing: [\.standardOutputContent, \.standardErrorContent],
                sourceLocation: sourceLocation
            ) { [root = root as Swift.String, directory = directory as Swift.String, stated = stated as [Swift.String: Swift.String], arguments = arguments as [Swift.String]] in
                try Rule.Application.Stage.enter(root, stated, in: directory)
                await Command.main(Rule.Application.CLI.self, initial: .init(Rule.Application.Lint()), arguments: arguments)
            }
            let ended = try #require(result, sourceLocation: sourceLocation)
            return (Swift.String(decoding: ended.standardOutputContent, as: Swift.UTF8.self), Swift.String(decoding: ended.standardErrorContent, as: Swift.UTF8.self))
        }
    }
#endif
