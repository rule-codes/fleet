#if Command
    import Fleet_Command_Test_Support
    import Fleet_Counted
    import Source
    import Source_Swift
    import File_System
    import Fleet
    import Fleet_Sweep
    import Git
    import Git_Client
    import Package
    import Process
    import Fleet_Policy
    import Testing

    @testable import Fleet_Command

    @Suite(.tested) struct `Fleet.Application.Version.revisions Tests` {
        typealias Files = Fleet.Application.Lint.Comparison.Fixture

        static func manifest(_ name: Swift.String, dependencies: Swift.String, target: Swift.String) -> Swift.String {
            """
            // swift-tools-version: 6.2
            import PackageDescription
            let package = Package(
                name: "\(name)",
                products: [.library(name: "\(target)", targets: ["\(target)"])],
                dependencies: [\(dependencies)],
                targets: [.target(name: "\(target)")]
            )

            """
        }

        static func resolve(_ verb: Swift.String, in root: File.Path) throws(Fleet::Fleet.Error) -> [Swift.String: Swift.String] {
            let ran: Process.Output
            do throws(Process.Error) {
                ran = try Process.Spawn.run(
                    .init(executable: "/usr/bin/env", arguments: ["swift", "package", verb], stdout: .pipe, stderr: .pipe, directory: root)
                )
            } catch {
                throw .process("swift package \(verb): \(error)")
            }
            #expect(ran.status == .exited(code: 0), "\(Swift.String(decoding: ran.stderr ?? [], as: Swift.UTF8.self))")
            return Fleet.Application.Version.revisions(in: try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/Package.resolved")))
        }

        @Test(.tested) func `a change to a package a check takes its code from moves its key, and no other check's`() throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-revisions-tests", key: "", suffix: "")
            let top = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-revisions-tests-"))
            defer { try? top.delete.recursive() }
            let second = File.Path("\(top.path)/rule-codes/source")
            let first = File.Path("\(top.path)/first")
            try File.Directory(File.Path("\(second)/Sources/Source")).create.recursive()
            try File.Directory(File.Path("\(first)/Sources/First")).create.recursive()
            try Git.Client().initialize(at: second, worktree: .created)
            try Files.run(["symbolic-ref", "HEAD", "refs/heads/main"], at: second)
            try Files.write(Self.manifest("source", dependencies: "", target: "Source"), to: "Package.swift", in: second)
            try Files.write("public enum Source {}\n", to: "Sources/Source/Source.swift", in: second)
            try Files.commit("start", at: second)
            let dependency = ".package(url: \"file://\(second)\", branch: \"main\")"
            try Files.write(Self.manifest("first", dependencies: dependency, target: "First"), to: "Package.swift", in: first)
            try Files.write("public enum First {}\n", to: "Sources/First/First.swift", in: first)

            let before = try Self.resolve("resolve", in: first)
            try Files.write("public enum Source { public static let changed = true }\n", to: "Sources/Source/Source.swift", in: second)
            try Files.commit("change", at: second)
            let after = try Self.resolve("update", in: first)

            #expect(before["source"] != nil)
            #expect(before["source"] != after["source"])
            let moved = Fleet::Fleet.Sweep.Method.allCases.filter { method in
                method.version(listing: "", revisions: before) != method.version(listing: "", revisions: after)
            }
            #expect(moved == Fleet::Fleet.Sweep.Method.allCases.filter { $0.packages.contains("source") })
            #expect(moved.contains(.conformances) && !moved.contains(.validate) && !moved.contains(.tests))
            #expect(
                Fleet::Fleet.Sweep.Lint.Identity.id(listing: "", revisions: before, rules: Fleet::Fleet.Policy.current.rules)
                    != Fleet::Fleet.Sweep.Lint.Identity.id(listing: "", revisions: after, rules: Fleet::Fleet.Policy.current.rules)
            )
        }

        @Test(.tested) func `what is no resolved file names no revision`() {
            #expect(Fleet.Application.Version.revisions(in: "").isEmpty)
        }

        static let plumbing: Swift.Set<Swift.String> = [
            "ascii", "async", "byte", "cardinal", "command", "console", "diagnostic", "ecma-48", "either", "environment",
            "file-system", "git",
            "ietf-rfc-4648", "ietf-rfc-9923", "iso-4217", "iso-8601-1", "iso-9945", "json", "nist-fips-180", "path", "process", "product",
            "standard-library-extensions", "sweep", "tagged", "text", "thread", "time", "version",
        ]

        @Test(.tested) func `each package a check's code imports is in the check's key or is one that decides no result`() throws {
            let root = #filePath.split(separator: "/").dropLast(3).map { "/\($0)" }.joined()
            var packages: [Swift.String: Swift.String] = [:]
            let manifest = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/Package.swift"))
            for piece in manifest.split(separator: ".product(name: \"").dropFirst() {
                let quoted = piece.split(separator: "\"", maxSplits: 3)
                guard quoted.count > 2, quoted[1].contains("package:") else { continue }
                packages[Package::Package.Module(of: Swift.String(quoted[0])).name] = Swift.String(quoted[2])
            }
            let files = try Fleet.Application.Allocations.swiftFiles(under: "\(root)/Sources").map { file throws(Fleet::Fleet.Error) in
                let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                return (
                    path: Swift.String(file.dropFirst(root.count + 1)),
                    imports: Source::Source.Swift.imports(in: text) + Source::Source.Swift.guarded(in: text)
                )
            }
            let keys =
                Fleet::Fleet.Sweep.Method.allCases.map { (name: $0.rawValue, prefixes: $0.prefixes, packages: $0.packages) }
                + [(name: "lint", prefixes: Fleet::Fleet.Sweep.Lint.Identity.prefixes, packages: Fleet::Fleet.Sweep.Lint.Identity.packages)]
            for key in keys {
                let taken = Swift.Set(
                    files.filter { file in key.prefixes.contains { file.path.hasPrefix($0) } }.flatMap(\.imports).compactMap { packages[$0] }
                )
                #expect(taken.subtracting(Self.plumbing).subtracting(key.packages).sorted() == [], "\(key.name)")
                #expect(key.name != "lint" || taken.isSuperset(of: ["lint", "swift-syntax"]))
            }
        }
    }
#endif
