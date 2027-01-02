#if Command
    import Fleet_Command_Test_Support
    import File_System
    import Fleet
    import Fleet_Composition
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Compose.Reading Tests` {
        static func write(
            _ name: Swift.String,
            under root: Swift.String,
            taking address: Swift.String? = nil
        ) throws {
            let checkout = "\(root)/\(name)"
            try Fleet.Application.Allocations.create("\(checkout)/Sources/\(name)")
            let dependencies =
                address.map { "dependencies: [.package(url: \"\($0)\", branch: \"main\")], " } ?? ""
            let manifest = """
                // swift-tools-version: 6.4

                import PackageDescription

                let package = Package(
                    name: "\(name)",
                    products: [.library(name: "\(name)", targets: ["\(name)"])],
                    \(dependencies)targets: [.target(name: "\(name)")]
                )

                """
            try Fleet.Application.Rename.write(
                manifest,
                to: Fleet.Application.Compose.path("\(checkout)/Package.swift")
            )
            try Fleet.Application.Rename.write(
                "public let value = 1\n",
                to: Fleet.Application.Compose.path("\(checkout)/Sources/\(name)/Value.swift")
            )
        }

        @Test
        func
            `of three repositories one takes a repository that cannot be added, and the other two are built`()
            async throws
        {
            let root = "/tmp/rule-compose-unreadable-\(Swift.UInt64.random(in: .min ... .max))"
            try Self.write("first", under: root)
            try Self.write("second", under: root)
            try Self.write(
                "third",
                under: root,
                taking: "https://github.com/rule-codes/unreadable-fixture"
            )
            try Fleet.Application.Allocations.create("\(root)/composition/checkouts/unreadable-fixture")
            let compose = Fleet.Application.Compose(
                repositories: ["\(root)/first", "\(root)/second", "\(root)/third"],
                into: "\(root)/composition",
                build: true
            )
            let directory = try Fleet.Application.Compose.directory("\(root)/composition")

            let reading = try await compose.reading(under: directory, leavesOut: true)
            #expect(reading.members.map { "\($0.name)" }.sorted() == ["first", "second"])
            #expect(reading.unreadable.map { "\($0.member.name)" } == ["third"])

            let results = try await compose.built(
                reading.members,
                unreadable: reading.unreadable,
                in: directory
            )
            #expect(
                results.map { "\($0.name) \($0.state.rawValue)" } == [
                    "first green", "second green", "third notrun",
                ],
                "\(results.map { "\($0.name): \($0.detail)" }.joined(separator: "\n"))"
            )
            #expect(results.last?.detail == "it takes a repository this runner cannot read")

            await #expect(throws: Fleet.Error.self) {
                _ = try await compose.members(under: directory)
            }
        }

        @Test
        func
            `a repository that depends on one left out is left out too, and the unreadable one is not named`()
        {
            let members = [
                Fleet.Application.Compose.member("direct", depending: ["gone"]),
                Fleet.Application.Compose.member("indirect", depending: ["direct"]),
                Fleet.Application.Compose.member("other"),
            ]
            let left = Fleet.Application.Compose.Reading.leaving(["gone"], among: members)
            #expect(left.map { "\($0.member.name)" } == ["direct", "indirect"])
            #expect(
                left.allSatisfy {
                    $0.detail.contains(Fleet.Application.Compose.Reading.unreadable)
                        && !$0.detail.contains("gone")
                }
            )
        }
    }
#endif
