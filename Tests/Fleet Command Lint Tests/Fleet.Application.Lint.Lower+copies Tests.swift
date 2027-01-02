#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Lint.Lower.Test {
        @Suite(.instance, .hang) struct `Copies Test` {
            typealias Lower = Fleet.Application.Lint.Lower
            typealias Fixture = Fleet.Application.Lint.Comparison.Fixture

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

            static let made = """
                init(_ values: [Int]) {
                    var held: [Int] = []
                    for value in values where value > 0 {
                        held.append(value)
                        held.append(value + value)
                    }
                    self.values = held.sorted().reversed().map { $0 }
                }
                """

            static func said(_ lower: String, at place: String = "Lower.swift", upper: String? = nil, also pins: [String] = []) throws -> Lower.Copies {
                let fixture = try Self.checkout("")
                defer { try? fixture.root.delete.recursive() }
                if let upper { try Fixture.write(upper, to: "Sources/A/Doubled.swift", in: fixture.checkout) }
                let resolved = (["a"] + pins).map { #"{"location":"https://github.com/rule-codes/\#($0)","state":{"revision":"a69ba08e8cd276f2b8f7c8f0eb879b8e82dcb2ac"}}"# }
                try Fixture.write(#"{"pins":[\#(resolved.joined(separator: ","))]}"#, to: "Package.resolved", in: fixture.checkout)
                for name in ["a"] + pins {
                    let sources = File.Path("\(fixture.checkout)/.build/checkouts/\(name)/Sources/A")
                    try File.Directory(File.Path("\(sources)/Generated")).create.recursive()
                    try Fixture.write(lower, to: place, in: sources)
                }
                return Lower.copies(at: fixture.checkout, git: Git.Client())
            }

            static let lower = "public enum Lower {}\nextension Lower {\npublic \(doubled)\n}\n"

            @Test func `of two packages beneath with the function, the first by its name is said`() throws {
                let copies = try Self.said(Self.lower, also: ["z", "b"])
                #expect(copies.failing.count == 1)
                #expect(copies.failing.first?.contains("one in rule-codes/a ") == true)
            }

            @Test func `an added initializer that a package beneath makes public is found by the name of its type`() throws {
                let copies = try Self.said(
                    "public struct Upper {\nlet values: [Int]\npublic \(Self.made)\n}\n",
                    upper: "struct Upper {\nlet values: [Int]\n\(Self.made)\n}\n"
                )
                #expect(copies.failing.count == 1)
                #expect(copies.failing.first?.contains("[lower copy] init(_:) is the same function as one in rule-codes/a ") == true)
            }

            @Test func `a copy that a protocol of the type asks for gives no error`() throws {
                let body = Self.doubled.replacing("static func doubled(", with: "func makeIterator(")
                let copies = try Self.said(
                    "public struct Upper {\npublic \(body)\n}\n",
                    upper: "struct Upper: Sequence {}\nextension Upper {\n\(body)\n}\n"
                )
                #expect(copies == .init())
                let unasked = try Self.said("public struct Upper {\npublic \(body)\n}\n", upper: "struct Upper {}\nextension Upper {\n\(body)\n}\n")
                #expect(unasked.failing.count == 1)
            }

            @Test(arguments: ["Generated/Lower.swift", "Lower.md"])
            func `a generated file and a file that is no Swift beneath are not compared`(place: String) throws {
                #expect(try Self.said(Self.lower, at: place) == .init())
            }

            @Test func `a package beneath without sources is not passed over in silence`() throws {
                let fixture = try Self.checkout("", resolving: false)
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write(Fleet.Application.Lint.Lower.Test.resolved, to: "Package.resolved", in: fixture.checkout)
                let copies = Lower.copies(at: fixture.checkout, git: Git.Client())
                #expect(copies.failing == [])
                #expect(copies.said.first?.contains("nothing was compared: UNMEASURED: cannot read ") == true)
                #expect(copies.said.first?.contains("Sources: ") == true)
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
