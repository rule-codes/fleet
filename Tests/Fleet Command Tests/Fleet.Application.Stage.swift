#if Command && !os(Windows)
    import Command
    import File_System
    import Process_Current
    import Fleet
    import Fleet_Composition
    import Fleet_Policy
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application {
        final class Stage: Sendable {
            let root: Swift.String

            init() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-stage", key: "", suffix: "")
                let folder = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-stage-"))"
                try Fleet.Application.Compose.make("\(folder)/bin")
                root = "\(try Fleet.Application.Rename.resolved(folder))"
                try write("", to: "calls")
            }

            deinit { Fleet.Application.Sweep.remove(root) }
        }
    }

    extension Fleet.Application.Stage {
        typealias Ended = (out: Swift.String, err: Swift.String)

        func write(_ text: Swift.String, to file: Swift.String) throws {
            let path = "\(root)/\(file)"
            let end = try #require(path.lastIndex(of: "/"))
            try Fleet.Application.Compose.make(Swift.String(path[..<end]))
            try Fleet.Application.Compose.write(text, at: path)
        }

        func text(_ file: Swift.String) throws -> Swift.String {
            try Fleet::Fleet.Composition.text(at: Fleet.Application.Compose.path("\(root)/\(file)"))
        }

        func exists(_ file: Swift.String) throws -> Swift.Bool {
            File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/\(file)"))
        }

        func tool(_ name: Swift.String, _ body: Swift.String) throws {
            try write("#!/bin/sh\necho \"\(name) $(echo $*)\" >> '\(root)/calls'\n\(body)\n", to: "bin/\(name).sh")
        }

        func program(_ text: Swift.String, at file: Swift.String) async throws {
            try write(text, to: "\(file).sh")
            let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "cp \"$1.sh\" \"$1\" && chmod +x \"$1\"", "sh", "\(root)/\(file)"])
            guard made.code == 0 else { throw Fleet.Error.process(made.err) }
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
            try Fleet.Application.Compose.make(directory)
            let capture = "\(root)-ended-\(Swift.UInt64.random(in: .min ... .max))"
            defer {
                Fleet.Application.Sweep.remove("\(capture).out")
                Fleet.Application.Sweep.remove("\(capture).err")
            }
            let result = await #expect(processExitsWith: .exitCode(code), sourceLocation: sourceLocation) {
                [
                    root = root as Swift.String, directory = directory as Swift.String, capture = capture as Swift.String, stated = stated as [Swift.String: Swift.String],
                    arguments = arguments as [Swift.String]
                ] in
                try await Fleet.Policy.$current.withValue(.tested) {
                    try Fleet.Application.Stage.capture(into: capture)
                    try Fleet.Application.Stage.enter(root, stated, in: directory)
                    await Command.main(Fleet.Application.CLI.self, initial: .init(Fleet.Application.Lint()), arguments: arguments)
                }
            }
            let out = try? Fleet::Fleet.Composition.text(at: Fleet.Application.Compose.path("\(capture).out"))
            let err = try? Fleet::Fleet.Composition.text(at: Fleet.Application.Compose.path("\(capture).err"))
            _ = try #require(
                result,
                "rule \(arguments.joined(separator: " ")) did not end with \(code)\nstandard error:\n\(err ?? "")\noutput:\n\(out ?? "")",
                sourceLocation: sourceLocation
            )
            return (out ?? "", err ?? "")
        }
    }
#endif
