#if Command && !os(Windows)
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Lint.Lower.Test {
        @Suite(.timeLimit(.minutes(5))) struct `Copies Test` {
            typealias Lower = Fleet.Application.Lint.Lower
            typealias Fixture = Fleet.Application.Lint.Comparison.Test.Fixture

            static let doubled = """
                static func doubled(_ values: [Int]) -> [Int] {
                    var held: [Int] = []
                    for value in values where value > 0 {
                        held.append(value)
                        held.append(value + value)
                    }
                    return held.sorted().reversed().map { $0 }
                }
                """

            static func checkout(_ lower: String, resolving: Bool = true) throws -> Fixture {
                let fixture = try Fleet.Application.Lint.Lower.Test.fixture()
                try Fixture.write("enum Upper {}\nextension Upper {\n\(doubled)\n}\n", to: "Sources/A/Doubled.swift", in: fixture.checkout)
                guard resolving else { return fixture }
                try Fixture.write(Fleet.Application.Lint.Lower.Test.resolved, to: "Package.resolved", in: fixture.checkout)
                let sources = File.Path("\(fixture.checkout)/.build/checkouts/a/Sources/A")
                try File.Directory(sources).create.recursive()
                try Fixture.write(lower, to: "Lower.swift", in: sources)
                return fixture
            }

            @Test func `an added function that a package beneath makes public is an error at its line`() throws {
                let fixture = try Self.checkout("public enum Lower {}\nextension Lower {\npublic \(Self.doubled)\n}\n")
                defer { try? fixture.root.delete.recursive() }
                let copies = Lower.copies(at: fixture.checkout, git: Git.Client())
                #expect(copies.said == [])
                #expect(
                    copies.failing == [
                        "Sources/A/Doubled.swift:3:1: error: [lower copy] doubled(_:) is the same function as one in rule-codes/a "
                            + "(a/Sources/A/Lower.swift:3); call that one and remove this one"
                    ]
                )
            }

            @Test func `a function beneath that cannot be called gives no error`() throws {
                let fixture = try Self.checkout("public enum Lower {}\nextension Lower {\n\(Self.doubled)\n}\n")
                defer { try? fixture.root.delete.recursive() }
                #expect(Lower.copies(at: fixture.checkout, git: Git.Client()) == .init())
            }

            @Test func `without Package.resolved nothing is compared, and a line says so`() throws {
                let fixture = try Self.checkout("", resolving: false)
                defer { try? fixture.root.delete.recursive() }
                let copies = Lower.copies(at: fixture.checkout, git: Git.Client())
                #expect(copies.failing == [])
                #expect(copies.said.first?.contains("nothing was compared: UNMEASURED: there is no Package.resolved") == true)
            }
        }
    }
#endif
