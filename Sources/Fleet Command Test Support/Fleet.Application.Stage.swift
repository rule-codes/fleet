#if Command && !os(Windows)
    import Command
    package import File_System
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Policy
    package import Testing

    import Fleet_Command

    extension Fleet.Application {
        package final class Stage: Sendable {
            package let root: Swift.String

            package init() throws {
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
        package typealias Ended = (out: Swift.String, err: Swift.String)

        package func write(_ text: Swift.String, to file: File.Path) throws {
            let path = "\(root)/\(file)"
            let end = try #require(path.lastIndex(of: "/"))
            try Fleet.Application.Compose.make(Swift.String(path[..<end]))
            try Fleet.Application.Compose.write(text, at: path)
        }

        package func text(_ file: File.Path) throws -> Swift.String {
            try Fleet::Fleet.Composition.text(at: Fleet.Application.Compose.path("\(root)/\(file)"))
        }

        package func exists(_ file: File.Path) throws -> Swift.Bool {
            File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/\(file)"))
        }

        package func tool(_ name: Swift.String, _ body: Swift.String) throws {
            try write("#!/bin/sh\necho \"\(name) $(echo $*)\" >> '\(root)/calls'\n\(body)\n", to: "bin/\(name).sh")
        }

        package func program(_ text: Swift.String, at file: File.Path) async throws {
            try write(text, to: "\(file).sh")
            let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "cp \"$1.sh\" \"$1\" && chmod +x \"$1\"", "sh", "\(root)/\(file)"])
            guard made.code == 0 else { throw Fleet.Error.process(made.err) }
        }

        package var calls: [Swift.String] {
            get throws { try text("calls").split(separator: "\n").map(Swift.String.init) }
        }

        package static let install = "for file in *.sh; do [ -e \"$file\" ] || continue; cp \"$file\" \"${file%.sh}\"; chmod +x \"${file%.sh}\"; done"

        package func run(
            _ arguments: Swift.String...,
            exit code: Swift.Int32 = 0,
            in folder: File.Path? = nil,
            environment: [Swift.String: Swift.String] = [:],
            sourceLocation: SourceLocation = #_sourceLocation
        ) async throws -> Ended {
            try await run(arguments, exit: code, in: folder, environment: environment, sourceLocation: sourceLocation)
        }

        package func run(
            _ arguments: [Swift.String],
            exit code: Swift.Int32 = 0,
            in folder: File.Path? = nil,
            environment: [Swift.String: Swift.String] = [:],
            sourceLocation: SourceLocation = #_sourceLocation
        ) async throws -> Ended {
            let (root, stated) = (root, environment)
            let directory: File.Path = folder.map { "\(root)/\($0)" } ?? "\(root)"
            try Fleet.Application.Compose.make("\(directory)")
            let capture: File.Path = "\(root)-ended-\(Swift.UInt64.random(in: .min ... .max))"
            defer {
                Fleet.Application.Sweep.remove("\(capture).out")
                Fleet.Application.Sweep.remove("\(capture).err")
            }
            let result = await #expect(processExitsWith: .exitCode(code), sourceLocation: sourceLocation) {
                [
                    root = root as Swift.String, directory = directory as File.Path, capture = capture as File.Path, stated = stated as [Swift.String: Swift.String],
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
