#if Command && !os(Windows)
    import Environment
    import File_System
    import Foundation
    import Rule
    import Rule_Composition

    @testable import Rule_Command

    struct Scene: Swift.Sendable, Swift.Codable {
        let root: Swift.String
    }

    extension Scene {
        init() throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-scene-tests", key: "", suffix: "")
            let made = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-scene-"))"
            try Rule.Application.Compose.make("\(made)/bin")
            root = try Rule.Application.Conformances.absolute(made)
        }

        func remove() { Rule.Application.Sweep.remove(root) }

        func write(_ text: Swift.String, at path: Swift.String) throws {
            let folder = path.split(separator: "/").dropLast().joined(separator: "/")
            try Rule.Application.Compose.make("\(root)/\(folder)")
            try Rule.Application.Compose.write(text, at: "\(root)/\(path)")
        }

        func text(_ path: Swift.String) throws -> Swift.String { try Rule::Rule.Composition.text(at: File.Path("\(root)/\(path)")) }

        func holds(_ path: Swift.String) -> Swift.Bool { File.System.Stat.exists(at: File.Path("\(root)/\(path)")) }

        func program(_ name: Swift.String, _ body: Swift.String) async throws {
            try write("#!/bin/sh\n\(body)\n", at: "bin/\(name)")
            try await run(["chmod", "+x", "\(root)/bin/\(name)"])
        }

        @discardableResult
        func run(_ command: [Swift.String], in folder: Swift.String = "") async throws -> Swift.String {
            let ran = try await Rule.Application.Sweep.Lint.run(["env", "-C", "\(root)/\(folder)"] + command)
            guard ran.code == 0 else { throw Rule.Error.process("\(command.joined(separator: " ")): \(ran.err)") }
            return Swift.String(ran.out.prefix { !$0.isNewline })
        }

        @discardableResult
        func commit(_ folder: Swift.String) async throws -> Swift.String {
            try await run(["git", "add", "--all"], in: folder)
            let identity = ["-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false"]
            try await run(["git"] + identity + ["commit", "--quiet", "--allow-empty", "--message", "c"], in: folder)
            return try await run(["git", "rev-parse", "HEAD"], in: folder)
        }

        static func redirect(_ origin: Swift.String) throws {
            let variables = [
                "COUNT": "2", "KEY_0": "url.\(origin).insteadOf", "VALUE_0": "https://github.com/", "KEY_1": "core.hooksPath", "VALUE_1": "/dev/null",
            ]
            for (name, value) in variables { try Environment.write("GIT_CONFIG_\(name)", to: value) }
        }

        func enter(_ folder: Swift.String = "") throws {
            guard FileManager.default.changeCurrentDirectoryPath("\(root)/\(folder)") else { throw Rule.Error.filesystem("no folder \(folder)") }
            try Environment.write("PATH", to: "\(root)/bin:\(Environment.read("PATH") ?? "")")
        }
    }
#endif
