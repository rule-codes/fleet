#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_CI_Canon
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.CI.Command+run Tests` {
        typealias Stage = Fleet.Application.Stage

        static func ci(_ stage: Stage, _ arguments: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Stage.Ended {
            try await stage.run(["ci", "--"] + arguments, exit: code)
        }

        @Test
        func `the canonical gitignore is written over a target, and over none`() async throws {
            let stage = try Stage()
            let canon = `Fleet.CI.Command.Gitignore Tests`.Test.canon
            try stage.write(canon, to: "canon")
            try stage.write("# tail\n", to: "target")
            for target in [[], ["--target", "\(stage.root)/target"], ["--target", "\(stage.root)/absent"]] {
                #expect(try await stage.run(["ci", "--", "render-gitignore", "--canon", "\(stage.root)/canon"] + target).out == canon)
            }
            try stage.write("no canon\n", to: "wrong")
            #expect(try await Self.ci(stage, "render-gitignore", "--canon", "\(stage.root)/wrong", exit: 2).err.hasPrefix("rule codes ci: "))
            for path in ["\(stage.root)/absent", ""] {
                #expect(try await Self.ci(stage, "render-gitignore", "--canon", path, exit: 2).err == "rule codes ci: could not read `\(path)`\n")
            }
        }

        @Test(
            arguments: [
                ([], "expected render-gitignore"),
                (["build"], "unknown command `build`"),
                (["render-gitignore"], "missing required --canon"),
                (["render-gitignore", "--canon"], "--canon requires a value"),
                (["render-gitignore", "--canon", "--target"], "--canon requires a value"),
                (["render-gitignore", "--other", "a"], "unknown argument `--other`"),
                (["render-gitignore", "--canon", "a", "--canon", "b"], "--canon may appear once"),
            ] as [([Swift.String], Swift.String)]
        )
        func `a command that cannot be read is refused with what is wrong`(arguments: [Swift.String], said: Swift.String) async throws {
            let ended = try await Stage().run(["ci", "--"] + arguments, exit: 2)
            #expect(ended.err == "rule codes ci: \(said)\n")
        }

        @Test
        func `source refuses arguments it cannot take, and says how it is used`() async throws {
            let stage = try Stage()
            #expect(try await Self.ci(stage, "source", "--help").out == Fleet.CI.Command.Source.usage + "\n")
            let commit = Swift.String(repeating: "a", count: 40)
            for (repository, revision, root, more, said) in [
                ("kit", commit, "/x", [], "--repository must be owner/name"),
                ("o/kit", Swift.String(repeating: "g", count: 40), "/x", [], "--revision must be an exact lowercase 40-character commit"),
                ("o/kit", "a", "/x", [], "--revision must be an exact lowercase 40-character commit"),
                ("o/kit", commit, "x", [], "--root must be an absolute package path"),
                ("o/kit", commit, "/x", ["--jobs", "0"], "--jobs must be positive"),
                ("o/kit", commit, "/x", ["--exit-policy", "none"], "--exit-policy must be advisory or strict"),
            ] as [(Swift.String, Swift.String, Swift.String, [Swift.String], Swift.String)] {
                let ended = try await stage.run(["ci", "--", "source", "--repository", repository, "--revision", revision, "--root", root] + more, exit: 64)
                #expect(ended.err.hasPrefix("rule codes ci source: ") && ended.err.contains(said), "\(ended.err)")
            }
            let unread = try await Self.ci(stage, "source", "--repository", "o/kit", "--revision", commit, "--root", "/x", "--inventory", "\(stage.root)/absent", exit: 2)
            #expect(unread.err.hasPrefix("rule codes ci source: ") && unread.err.contains("absent"))
        }

        static func package(_ manifest: Swift.String, files: [Swift.String: Swift.String] = [:]) async throws -> Stage {
            let stage = try Stage()
            try stage.write("// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"kit\", \(manifest))\n", to: "kit/Package.swift")
            try stage.write("public enum Kit {}\n", to: "kit/Sources/Kit/Kit.swift")
            for (file, text) in files { try stage.write(text, to: "kit/\(file)") }
            _ = try await stage.repository("kit")
            try stage.write(#"{"placement": [{"repository": "rule-codes/kit", "class": "atom", "visibility": "public"}, {"repository": "rule-forks/kit", "class": "fork"}]}"#, to: "inventory.json")
            return stage
        }

        static func validate(_ stage: Stage, repository: Swift.String = "rule-codes/kit", exit code: Swift.Int32) async throws -> Stage.Ended {
            try await Self.ci(stage, "package", "validate", "--repository", repository, "--root", "\(stage.root)/kit", "--inventory", "\(stage.root)/inventory.json", exit: code)
        }

        static let plain = "targets: [.target(name: \"Kit\")]"

        @Test
        func `package validate names each finding of a package, and refuses it for one that holds`() async throws {
            let stage = try await Self.package(
                "dependencies: [.package(url: \"https://github.com/rule-codes/byte\", branch: \"next\")], targets: [.target(name: \"Kit\"), .target(name: \"Kit Test Support\", dependencies: [\"Kit\"])]"
            )
            try stage.write("public enum Support {}\n", to: "kit/Sources/Kit Test Support/Support.swift")
            _ = try await Fleet.Application.Sweep.Lint.run(["ln", "-s", "gone", "\(stage.root)/kit/link"])
            let out = try await Self.validate(stage, exit: 1).out
            #expect(out.contains("rule-codes/kit\tBRANCH-PIN-001\tPackage.swift: `https://github.com/rule-codes/byte` pinned to branch \"next\"; Rule dependencies use main\n"), "\(out)")
            #expect(out.contains("rule-codes/kit\tTEST-SUPPORT-INTEGRITY\tKit Test Support depends on non-support target Kit\n"))
            #expect(out.contains("rule-codes/kit\tBROKEN-SYMLINK\tlink\n"))
        }

        @Test
        func `a fork without a baseline is refused, and what the inventory does not hold is judged without it`() async throws {
            let stage = try await Self.package(Self.plain)
            #expect(try await Self.validate(stage, repository: "rule-forks/kit", exit: 1).out.contains("rule-forks/kit\tFORK-BASELINE\tcensus states no baseline"))
            #expect(try await !Self.validate(stage, repository: "o/kit", exit: 1).out.contains("FORK-BASELINE"))
        }

        @Test
        func `package validate says what it lacks and what it cannot read`() async throws {
            let stage = try await Self.package(Self.plain)
            for arguments in [["package"], ["package", "build"]] {
                #expect(try await stage.run(["ci", "--"] + arguments, exit: 1).err == "rule codes ci: package requires validate\n")
            }
            for arguments in [[], ["--repository", "o/kit"], ["--root", "/x"], ["--root", "/x", "--repository"], ["--repository", "kit", "--root", "/x"]] {
                #expect(try await stage.run(["ci", "--", "package", "validate"] + arguments, exit: 1).err == "rule codes ci: package validate requires --repository and --root\n")
            }
            let kind = try await Self.ci(stage, "package", "validate", "--repository", "o/kit", "--root", "/x", "--class", "atom", exit: 1).err
            #expect(kind == "rule codes ci: package validate takes no --class atom: census computes or states a library's class\n")
            #expect(
                try await Self.ci(stage, "package", "validate", "--repository", "o/kit", "--root", "\(stage.root)/gone", exit: 1).err.hasPrefix("rule codes ci: package validate could not read root: ")
            )
            #expect(try await Self.ci(stage, "package", "validate", "--repository", "o/kit", "--root", "/x\0y", exit: 1).err.hasPrefix("rule codes ci: package validate could not read root: "))
            let inventory = try await Self.ci(stage, "package", "validate", "--repository", "o/kit", "--root", "\(stage.root)/kit", "--inventory", "\(stage.root)/gone", exit: 1).err
            #expect(inventory.hasPrefix("rule codes ci: package validate could not read rule.codes' inventory: "), "\(inventory)")
            try stage.write("no manifest\n", to: "kit/Package.swift")
            #expect(try await Self.validate(stage, exit: 1).err.hasPrefix("rule codes ci: package validate could not "))
        }

        static func pin(_ location: Swift.String) -> Swift.String {
            #"{"pins": [{"identity": "byte", "kind": "remoteSourceControl", "location": "\#(location)", "state": {"revision": "\#(Swift.String(repeating: "a", count: 40))", "version": "1.0.0"}}], "version": 3}"#
        }

        @Test
        func `one identity at two places is refused in the manifests, and named where only a pin is stale`() async throws {
            let byte = "dependencies: [.package(url: \"https://github.com/one/byte\", from: \"1.0.0\")], \(Self.plain)"
            let stale = try await Self.package(byte, files: ["Package.resolved": Self.pin("https://github.com/two/byte")])
            let named = try await Self.validate(stale, exit: 1).out
            #expect(named.contains("rule-codes/kit\tIDENTITY-CONFLICT-STALE-PIN\tidentity 'byte' has distinct canonical locations: "), "\(named)")
            #expect(named.contains("one/byte [Package.swift]; ") && named.contains("two/byte [Package.resolved]"))
            let other = "// swift-tools-version: 6.1\nimport PackageDescription\nlet package = Package(name: \"kit\", \(byte.replacing("one", with: "two")))\n"
            let fatal = try await Self.package(byte, files: ["Package@swift-6.1.swift": other])
            #expect(try await Self.validate(fatal, exit: 1).out.contains("rule-codes/kit\tIDENTITY-CONFLICT\tidentity 'byte'"))
            let torn = try await Self.package(byte, files: ["Package.resolved": "no JSON"])
            #expect(try await Self.validate(torn, exit: 1).err.hasPrefix("rule codes ci: package validate could not read Package.resolved: "))
        }

        @Test
        func `the tracked files are judged by their names, and a folder that is no repository has none to read`() async throws {
            let stage = try await Self.package(Self.plain, files: ["Sources/Kit/value.swift": "\n", "README.md": "# Kit\n\nIt is RFC 1 compliant.\n"])
            let out = try await Self.validate(stage, exit: 1).out
            #expect(out.contains("rule-codes/kit\tFILE-NAME-001\t"), "\(out)")
            _ = try await Fleet.Application.Sweep.Lint.run(["rm", "-rf", "\(stage.root)/kit/.git"])
            #expect(try await Self.validate(stage, exit: 1).err.hasPrefix("rule codes ci: package validate could not read the tracked paths: "))
        }
    }
#endif
