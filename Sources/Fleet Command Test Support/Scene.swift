#if Command && !os(Windows)
    import Environment
    import File_System
    import Foundation
    import Fleet
    import Fleet_Composition

    import Fleet_Command

    package struct Scene: Swift.Sendable, Swift.Codable {
        package let root: Swift.String

        package init(root: Swift.String) { self.root = root }
    }

    extension Scene {
        package init() throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-scene-tests", key: "", suffix: "")
            let made = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-scene-"))"
            try Fleet.Application.Compose.make("\(made)/bin")
            root = try Fleet.Application.Conformances.absolute(made)
        }

        package func remove() { Fleet.Application.Sweep.remove(root) }

        package func write(_ text: Swift.String, at path: Swift.String) throws {
            let folder = path.split(separator: "/").dropLast().joined(separator: "/")
            try Fleet.Application.Compose.make("\(root)/\(folder)")
            try Fleet.Application.Compose.write(text, at: "\(root)/\(path)")
        }

        package func text(_ path: Swift.String) throws -> Swift.String { try Fleet::Fleet.Composition.text(at: File.Path("\(root)/\(path)")) }

        package func holds(_ path: Swift.String) -> Swift.Bool { File.System.Stat.exists(at: File.Path("\(root)/\(path)")) }

        package func program(_ name: Swift.String, _ body: Swift.String) async throws {
            try Script.install("#!/bin/sh\n\(body)\n", at: "\(root)/bin/\(name)")
        }

        @discardableResult
        package func run(_ command: [Swift.String], in folder: Swift.String = "") async throws -> Swift.String {
            let ran = try await Fleet.Application.Sweep.Lint.run(["env", "-C", "\(root)/\(folder)"] + command)
            guard ran.code == 0 else { throw Fleet.Error.process("\(command.joined(separator: " ")): \(ran.err)") }
            return Swift.String(ran.out.prefix { !$0.isNewline })
        }

        @discardableResult
        package func commit(_ folder: Swift.String) async throws -> Swift.String {
            try await run(["git", "add", "--all"], in: folder)
            let identity = ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false"]
            try await run(["git"] + identity + ["commit", "--quiet", "--allow-empty", "--message", "c"], in: folder)
            return try await run(["git", "rev-parse", "HEAD"], in: folder)
        }

        package static func redirect(_ origin: Swift.String) throws {
            let variables = [
                "COUNT": "2", "KEY_0": "url.\(origin).insteadOf", "VALUE_0": "https://github.com/", "KEY_1": "core.hooksPath", "VALUE_1": "/dev/null",
            ]
            for (name, value) in variables { try Environment.write("GIT_CONFIG_\(name)", to: value) }
        }

        package func enter(_ folder: Swift.String = "") throws {
            guard FileManager.default.changeCurrentDirectoryPath("\(root)/\(folder)") else { throw Fleet.Error.filesystem("no folder \(folder)") }
            try Environment.write("PATH", to: "\(root)/bin:\(Environment.read("PATH") ?? "")")
        }
    }
#endif
