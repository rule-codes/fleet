#if Command && !os(Windows)
    import File_System
    import Fleet
    import Fleet_Composition
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Sweep.Pinned Tests` {
        @Test
        func `the closure holds every listed package beneath the ones named, and no other`() {
            let pinned = Fleet.Application.Sweep.Pinned(
                heads: ["a": .init(sha: ""), "b": .init(sha: ""), "c": .init(sha: ""), "d": .init(sha: "")],
                graph: [
                    "a": .init(name: "a", kind: nil, files: 0, dependencies: ["b", "unlisted"]),
                    "b": .init(name: "b", kind: nil, files: 0, dependencies: ["c"]),
                ],
                directory: ""
            )

            #expect(pinned.closure(of: ["a"]) == ["a", "b", "c"])
        }

        @Test
        func `a dependency that moves after it was pinned resolves at its listed commit`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-pinned-tests", key: "", suffix: "")
            let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-pinned-"))"
            defer { Fleet.Application.Sweep.remove(work) }
            let dependency = "\(work)/origin/rule-codes/leaf"
            let root = "\(work)/top"
            try Fleet.Application.Compose.make("\(dependency)/Sources/Leaf")
            try Fleet.Application.Compose.make("\(root)/Sources/Top")
            try Fleet.Application.Compose.write(Self.manifest("leaf", target: "Leaf"), at: "\(dependency)/Package.swift")
            try Fleet.Application.Compose.write("public let leaf = 1\n", at: "\(dependency)/Sources/Leaf/Leaf.swift")
            try Fleet.Application.Compose.write(
                Self.manifest("top", target: "Top", dependency: ".package(url: \"https://github.com/rule-codes/leaf\", branch: \"main\")"),
                at: "\(root)/Package.swift"
            )
            try Fleet.Application.Compose.write("public let top = 1\n", at: "\(root)/Sources/Top/Top.swift")
            _ = try await Self.run(["git", "init", "--quiet", "--initial-branch", "main"], in: dependency)
            let listed = try await Self.commit(in: dependency)
            let pinned = Fleet.Application.Sweep.Pinned(
                heads: ["leaf": .init(sha: listed)],
                graph: [:],
                directory: "\(work)/pinned"
            )

            try await pinned.pin(root, to: ["leaf"], site: "\(work)/origin")
            try Fleet.Application.Compose.write("public let leaf = 2\n", at: "\(dependency)/Sources/Leaf/Leaf.swift")
            let moved = try await Self.commit(in: dependency)
            _ = try await Self.run(["swift", "package", "resolve"], in: root)

            let resolved = try Fleet::Fleet.Composition.text(at: File.Path("\(root)/Package.resolved"))
            #expect(resolved.contains(listed))
            #expect(!resolved.contains(moved))
            #expect(try Fleet.Application.Sweep.Pinned.mismatch(in: "\(root)/.build/checkouts", at: pinned.heads) == nil)
            #expect(
                try Fleet.Application.Sweep.Pinned.mismatch(in: "\(root)/.build/checkouts", at: ["leaf": .init(sha: moved)])
                    == "leaf is at \(listed.prefix(7)), not \(moved.prefix(7))"
            )

            try pinned.unpin(root)
            #expect(!File.System.Stat.exists(at: File.Path("\(root)/.swiftpm/configuration/mirrors.json")))
        }

        @Test
        func `a dependency taken from another repository of the same name is not judged`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-pinned-tests", key: "", suffix: "")
            let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-pinned-"))"
            defer { Fleet.Application.Sweep.remove(work) }
            let checkout = "\(work)/checkouts/leaf"
            try Fleet.Application.Compose.make(checkout)
            try Fleet.Application.Compose.write("leaf\n", at: "\(checkout)/leaf.txt")
            _ = try await Self.run(["git", "init", "--quiet", "--initial-branch", "main"], in: checkout)
            let taken = try await Self.commit(in: checkout)
            let listed = Swift.String(repeating: "0", count: 40)
            let heads: [Swift.String: Fleet.Application.Sweep.Head] = ["leaf": .init(sha: listed)]
            func mismatch(taking location: Swift.String) throws -> Swift.String? {
                try Fleet.Application.Compose.write(
                    "{\"object\": {\"dependencies\": [{\"subpath\": \"leaf\", \"packageRef\": {\"location\": \"\(location)\"}}]}}\n",
                    at: "\(work)/workspace-state.json"
                )
                return try Fleet.Application.Sweep.Pinned.mismatch(in: "\(work)/checkouts", at: heads)
            }
            let owner = Fleet.Application.Sweep.Head(sha: listed).owner
            let moved = "leaf is at \(taken.prefix(7)), not \(listed.prefix(7))"

            #expect(try mismatch(taking: "https://github.com/apple/leaf.git") == nil)
            #expect(try mismatch(taking: "https://github.com/\(owner)/leaf.git") == moved)
            #expect(try mismatch(taking: "https://github.com/\(owner)/leaf") == moved)
            #expect(try mismatch(taking: "\(work)/fleet/leaf") == moved)
        }

        @Test
        func `the package of tests in the folder Tests resolves at the listed commits too`() async throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-pinned-tests", key: "", suffix: "")
            let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-pinned-"))"
            defer { Fleet.Application.Sweep.remove(work) }
            var heads: [Swift.String: Fleet.Application.Sweep.Head] = [:]
            for (name, dependency) in [("top", "leaf"), ("leaf", "")] {
                heads[name] = .init(sha: try await `Fleet.Application.Sweep.Form Tests`.package(name, taking: dependency, in: "\(work)/origin/rule-codes"))
            }
            let root = "\(work)/origin/rule-codes/top"
            try Fleet.Application.Compose.make("\(root)/Tests/Nested")
            try Fleet.Application.Compose.write("import top_module\n", at: "\(root)/Tests/Nested/Nested.swift")
            try Fleet.Application.Compose.write(
                """
                // swift-tools-version: 6.4
                import PackageDescription

                let package = Package(
                    name: "testing",
                    dependencies: [.package(path: "..")],
                    targets: [.target(name: "Nested", dependencies: [.product(name: "top_module", package: "top")], path: "Nested")]
                )

                """,
                at: "\(root)/Tests/Package.swift"
            )
            let pinned = Fleet.Application.Sweep.Pinned(heads: heads, graph: [:], directory: "\(work)/pinned")

            try await pinned.pin(root, to: ["leaf"], site: "\(work)/origin")
            try Fleet.Application.Sweep.Form.apply(to: root)
            _ = try await Self.run(["swift", "package", "--package-path", "Tests", "--scratch-path", "\(work)/scratch", "resolve"], in: root)

            #expect(File.System.Stat.exists(at: File.Path("\(work)/scratch/checkouts/leaf")))
            #expect(try Fleet.Application.Sweep.Pinned.mismatch(in: "\(work)/scratch/checkouts", at: heads, mirrors: pinned.directory) == nil)
            try pinned.unpin(root)
            #expect(!File.System.Stat.exists(at: File.Path("\(root)/Tests/\(Fleet.Application.Sweep.Pinned.file)")))
        }

        @Test(.timeLimit(.minutes(5)))
        func `the versions of a list stand beside a package and its tests while it is pinned, and its own pin files come back`() async throws {
            let stage = try Fleet.Application.Stage()
            for file in ["Package.swift", "Tests/Package.swift", "Tests/Package.resolved"] { try stage.write("own \(file)\n", to: "top/\(file)") }
            _ = try await stage.repository("top")
            let leaf = "\(stage.root)/origin/acme"
            let sha = try await `Fleet.Application.Sweep.Form Tests`.package("leaf", taking: "", in: leaf)
            let pinned = Fleet.Application.Sweep.Pinned(
                heads: ["leaf": .init(sha: sha, owner: "acme")],
                graph: [:],
                directory: "\(stage.root)/pinned",
                versions: "versions\n"
            )
            let root = "\(stage.root)/top"
            try await pinned.pin(root, to: ["leaf", "unlisted"], released: false, site: "\(stage.root)/origin")
            for package in ["top", "top/Tests"] {
                #expect(try stage.text("\(package)/.swiftpm/configuration/mirrors.json").contains("https://github.com/acme/leaf"))
                #expect(try stage.text("\(package)/.swiftpm/configuration/versions.json") == "versions\n")
                #expect(try stage.text("\(package)/Package.resolved") == "versions\n")
            }
            #expect(try stage.text("pinned/leaf/Package.swift") == stage.text("origin/acme/leaf/Package.swift"))
            #expect(try stage.text("top/Package.swift") == "own Package.swift\n")

            try pinned.unpin(root)
            #expect(try !stage.exists("top/Package.resolved"))
            #expect(try stage.text("top/Tests/Package.resolved") == "own Tests/Package.resolved\n")
            for package in ["top", "top/Tests"] {
                #expect(try !stage.exists("\(package)/.swiftpm/configuration/mirrors.json"))
                #expect(try !stage.exists("\(package)/.swiftpm/configuration/versions.json"))
            }

            try stage.write("kept\n", to: "top/Package.resolved")
            try Fleet.Application.Sweep.Pinned(heads: [:], graph: [:], directory: "").unpin(root)
            #expect(try stage.text("top/Package.resolved") == "kept\n")
            #expect {
                try pinned.unpin("\(stage.root)/pinned")
            } throws: {
                "\($0)".contains("cannot put Package.resolved of \(stage.root)/pinned back: ")
            }
        }

        @Test(.timeLimit(.minutes(5)))
        func `a checkout is judged by the mirror it came from, and one that is no repository stands at no commit`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("a\n", to: "checkouts/leaf/file")
            let taken = try await stage.repository("checkouts/leaf")
            try stage.write("b\n", to: "mirrors/leaf/file")
            let mirror = try await stage.repository("mirrors/leaf")
            let heads: [Swift.String: Fleet.Application.Sweep.Head] = ["leaf": .init(sha: taken), "loose": .init(sha: taken)]
            func mismatch(mirrors: Swift.String = "") throws -> Swift.String? {
                try Fleet.Application.Sweep.Pinned.mismatch(in: "\(stage.root)/checkouts", at: heads, mirrors: mirrors)
            }
            #expect(try mismatch() == nil)
            #expect(try mismatch(mirrors: "\(stage.root)/mirrors") == "leaf is at \(taken.prefix(7)), not \(mirror.prefix(7))")
            #expect(try mismatch(mirrors: "\(stage.root)/none") == nil)
            try stage.write("", to: "mirrors/leaf/.git/HEAD")
            #expect(try mismatch(mirrors: "\(stage.root)/mirrors") == nil)
            try stage.write("x\n", to: "checkouts/unlisted/file")
            #expect(try mismatch() == nil)
            try stage.write("{}", to: "workspace-state.json")
            #expect(try mismatch() == nil)
            let state = #"{"object": {"dependencies": [{"subpath": "leaf"}, {"packageRef": {"location": "https://github.com/apple/leaf"}}]}}"#
            try stage.write(state, to: "workspace-state.json")
            try stage.write("", to: "checkouts/leaf/.git/HEAD")
            #expect(try mismatch() == "leaf is at , not \(taken.prefix(7))")
            #expect(try Fleet.Application.Sweep.Pinned.mismatch(in: "\(stage.root)/none", at: heads) == nil)
        }

        @Test(.timeLimit(.minutes(5)))
        func `a package that is pinned in the release form takes a renamed dependency by its present name`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.write(Self.manifest("top", target: "Top", dependency: ".package(url: \"https://github.com/rule-codes/old\", branch: \"main\")"), to: "top/Package.swift")
            let sha = try await `Fleet.Application.Sweep.Form Tests`.package("leaf", taking: "", in: "\(stage.root)/origin/rule-codes")
            let heads = ["leaf": Fleet.Application.Sweep.Head(sha: sha, former: ["rule-codes/old"])]
            let pinned = Fleet.Application.Sweep.Pinned(heads: heads, graph: [:], directory: "\(stage.root)/pinned")
            try await pinned.pin("\(stage.root)/top", to: ["leaf"], released: false, site: "\(stage.root)/origin")
            #expect(try stage.text("top/Package.swift").contains("https://github.com/rule-codes/old\""))
            try await pinned.pin("\(stage.root)/top", to: ["leaf"], site: "\(stage.root)/origin")
            #expect(try stage.text("top/Package.swift").contains("https://github.com/rule-codes/leaf\""))
        }

        @Test
        func `the environment names the mirrors only where there are some`() {
            let variable = Fleet.Application.Sweep.Pinned.variable
            #expect(Fleet.Application.Sweep.Pinned.environment(naming: File.Path("/m/mirrors.json"))[variable] == "/m/mirrors.json")
            #expect(Fleet.Application.Sweep.Pinned.environment(naming: nil)[variable] == nil)
        }

        @Test
        func `an address that ends with a slash names the same repository`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("a\n", to: "checkouts/leaf/file")
            _ = try await stage.repository("checkouts/leaf")
            for (location, isJudged) in [("https://github.com/RULE-codes/Leaf/", true), ("https://github.com/rule-codes/leaf.git/", true), ("https://github.com/apple/leaf/", false)] {
                try stage.write(#"{"object": {"dependencies": [{"subpath": "leaf", "packageRef": {"location": "\#(location)"}}]}}"#, to: "workspace-state.json")
                #expect(try (Fleet.Application.Sweep.Pinned.mismatch(in: "\(stage.root)/checkouts", at: ["leaf": .init(sha: "1234567890")]) != nil) == isJudged)
            }
        }
    }

    extension `Fleet.Application.Sweep.Pinned Tests` {
        static func manifest(_ name: Swift.String, target: Swift.String, dependency: Swift.String = "") -> Swift.String {
            let taken = dependency.isEmpty ? "" : ".product(name: \"Leaf\", package: \"leaf\")"
            return """
                // swift-tools-version: 6.4
                import PackageDescription

                let package = Package(
                    name: "\(name)",
                    products: [.library(name: "\(target)", targets: ["\(target)"])],
                    dependencies: [\(dependency)],
                    targets: [.target(name: "\(target)", dependencies: [\(taken)])]
                )

                """
        }

        static func run(_ command: [Swift.String], in directory: Swift.String) async throws -> Swift.String {
            let ran = try await Fleet.Application.Sweep.Lint.run(["env", "-C", directory] + command)
            try #require(ran.code == 0, "\(command.joined(separator: " ")): \(ran.err)")
            return Swift.String(ran.out.filter { !$0.isWhitespace })
        }

        static func commit(in directory: Swift.String) async throws -> Swift.String {
            _ = try await Self.run(["git", "add", "."], in: directory)
            _ = try await Self.run(
                ["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "c"],
                in: directory
            )
            return try await Self.run(["git", "rev-parse", "HEAD"], in: directory)
        }
    }
#endif
