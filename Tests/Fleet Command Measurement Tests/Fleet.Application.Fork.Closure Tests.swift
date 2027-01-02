#if Command && os(Linux)
    import Command
    import Glibc
    import JSON
    import Fleet
    import Fleet_Fork
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Fork.Closure Tests` {
        typealias Closure = Fleet.Application.Fork.Closure

        static let mit =
            "Permission is hereby granted, free of charge, to any person obtaining a copy. The above copyright notice and this permission notice shall be included.\n"

        static func manifest(_ dependencies: [Swift.String]) -> Swift.String {
            let packages = dependencies.map { ".package(url: \"https://github.com/acme/\($0)\", from: \"1.0.0\")" }.joined(separator: ", ")
            let products = dependencies.map { ".product(name: \"\($0)\", package: \"\($0)\")" }.joined(separator: ", ")
            return "let package = Package(name: \"p\", dependencies: [\(packages)], targets: [.target(name: \"P\", dependencies: [\(products)])])\n"
        }

        static func made(licence: Swift.String = Self.mit, lower: Swift.String = Self.mit, taking: Swift.String = "@_exported public import Lower\n") async throws -> Swift.String {
            let root = "/tmp/rule-fork-closure-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            for (name, dependencies, target, source, licence) in [
                ("app", ["lower"], "P", taking, licence), ("lower", [], "Lower", "public struct Lower {}\n", lower),
            ] {
                let folder = "\(root)/github/acme/\(name)"
                try Fleet.Application.Compose.make("\(folder)/Sources/\(target)")
                try Fleet.Application.Compose.write(Self.manifest(dependencies).replacing("\"P\"", with: "\"\(target)\""), at: "\(folder)/Package.swift")
                try Fleet.Application.Compose.write(source, at: "\(folder)/Sources/\(target)/\(target).swift")
                if !licence.isEmpty { try Fleet.Application.Compose.write(licence, at: "\(folder)/LICENSE.md") }
                for step in [["init", "--quiet"], ["add", "."], ["-c", "user.name=test", "-c", "user.email=test@example.com", "commit", "--quiet", "--message=a"]] {
                    let run = try await Fleet.Application.Sweep.Lint.run(["git", "-C", folder] + step)
                    #expect(run.code == 0, "\(step): \(run.err)")
                }
            }
            try Fleet.Application.Compose.write("[url \"file://\(root)/github/\"]\n\tinsteadOf = https://github.com/\n", at: "\(root)/gitconfig")
            return root
        }

        static func run(
            _ upstream: Swift.String,
            noticed: Swift.String = "",
            forks: Swift.String = "",
            in root: Swift.String,
            exits: ExitTest.Condition
        ) async throws -> (lines: [Swift.String], said: Swift.String) {
            try Fleet.Application.Compose.write(#"{"placement": [\#(forks)]}"#, at: "\(root)/inventory.json")
            let ended = await #expect(processExitsWith: exits, observing: [\.standardOutputContent, \.standardErrorContent]) {
                [root = root as Swift.String, upstream = upstream as Swift.String, noticed = noticed as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try #require(unsafe setenv("GIT_CONFIG_GLOBAL", "\(root)/gitconfig", 1) == 0)
                    var command = Closure(upstream: upstream, noticed: noticed, work: "\(root)/work", inventory: "\(root)/inventory.json")
                    do throws(Fleet::Fleet.Error) {
                        try await command.run()
                    } catch {
                        print("refused: \(error)")
                    }
                }
            }
            let result = try #require(ended)
            let output = Swift.String(decoding: result.standardOutputContent, as: Swift.UTF8.self)
            return (output.split(separator: "\n").map(Swift.String.init), Swift.String(decoding: result.standardErrorContent, as: Swift.UTF8.self))
        }

        @Test
        func `a package its users can notice is to fork first, until rule-forks has a fork of it`() async throws {
            let root = try await Self.made()
            defer { Fleet.Application.Sweep.remove(root) }
            try Fleet.Application.Compose.make("\(root)/work/acme-app/acme-app")
            try Fleet.Application.Compose.write("of an earlier run", at: "\(root)/work/acme-app/acme-app/README.md")
            let (lines, said) = try await Self.run("acme/app", in: root, exits: .exitCode(1))
            #expect(lines.first == "rule codes fork closure: https://github.com/acme/app", "\(said)")
            #expect(lines.dropFirst().first?.hasPrefix("1. acme/lower: to fork as rule-forks/acme-lower: ") == true, "\(lines)")
            #expect(try Fleet.Application.Sweep.Graph.entries(of: "\(root)/work/acme-app").isEmpty)

            let forked = #"{"repository": "rule-forks/acme-lower", "class": "fork", "upstream": "https://github.com/acme/lower"}"#
            let again = try await Self.run("acme/app", forks: forked, in: root, exits: .exitCode(0)).lines
            #expect(again.contains { $0.hasPrefix("1. acme/lower: forked as rule-forks/acme-lower: ") }, "\(again)")
        }

        @Test
        func `a package that only the own code uses is to take out, unless its behaviour is stated to reach users`() async throws {
            let root = try await Self.made(taking: "import Lower\n")
            defer { Fleet.Application.Sweep.remove(root) }
            let inner = try await Self.run("acme/app", in: root, exits: .exitCode(0)).lines
            #expect(inner.contains { $0.hasPrefix("1. acme/lower: to take out") }, "\(inner)")
            let noticed = try await Self.run("acme/app", noticed: "acme/lower", in: root, exits: .exitCode(1)).lines
            #expect(noticed.contains { $0.hasPrefix("1. acme/lower: to fork as rule-forks/acme-lower: ") }, "\(noticed)")
        }

        @Test
        func `an upstream whose licence rules it out is refused, unless it is forked already`() async throws {
            let root = try await Self.made(licence: "")
            defer { Fleet.Application.Sweep.remove(root) }
            let refused = try await Self.run("acme/app", in: root, exits: .success).lines
            #expect(refused.last?.contains("acme/app does not qualify as an upstream: it has no licence") == true, "\(refused)")
            let forked = #"{"repository": "rule-forks/acme-app", "class": "fork", "upstream": "https://github.com/acme/app"}"#
            #expect(try await Self.run("acme/app", forks: forked, in: root, exits: .exitCode(1)).lines.first == "rule codes fork closure: https://github.com/acme/app")
        }

        @Test
        func `what cannot be read is refused by name`() async throws {
            let root = try await Self.made()
            defer { Fleet.Application.Sweep.remove(root) }
            for (upstream, noticed, reason) in [
                ("app", "", "cannot read the upstream app; expected owner/name or a repository's address"),
                ("acme/app", "acme/lower,lower", "cannot read the package lower of --noticed; expected owner/name"),
                ("acme/absent", "", "cannot clone https://github.com/acme/absent and read its Package.swift"),
            ] {
                let lines = try await Self.run(upstream, noticed: noticed, in: root, exits: .success).lines
                #expect(lines.last?.contains(reason) == true, "\(lines)")
            }
        }

        @Test
        func `the options are read by their names`() throws {
            let command = try Command.parse(Closure.self, from: ["acme/app", "--noticed", "a/b", "--work", "w", "--inventory", "i"], initial: .init())
            #expect([command.upstream, command.noticed, command.work, command.inventory] == ["acme/app", "a/b", "w", "i"])
            #expect(Closure.configuration.name == "closure")
        }
    }
#endif
