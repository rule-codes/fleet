#if Command
    import Fleet_Command_Test_Support
    import Environment
    import File_System
    import Fleet
    import Git
    import Git_Client
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Lint.Conformed Tests` {
        typealias Conformed = Fleet.Application.Lint.Conformed
        typealias Fixture = `Fleet.Application.Lint.Counted Tests`.Fixture
        typealias Files = Fleet.Application.Lint.Comparison.Fixture

        static func row(_ type: Swift.String) -> Swift.String {
            #"{"target":"Core","type":"\#(type)","conformance":"Hashable","state":"missing","finding":"possible and missing"}"# + "\n"
        }

        static let green = #"{"target":"Core","type":"Whole","conformance":"Hashable","state":"declared"}"# + "\n" + #"{"package":"core","state":"green"}"# + "\n"

        static func measured(
            _ fixture: Fixture,
            now: Swift.String,
            before: @escaping @Sendable () throws(Fleet.Error) -> Swift.String
        ) async -> Conformed {
            await Conformed.measure(at: fixture.checkout, git: Git.Client()) { root, files async throws(Fleet.Error) in
                #expect(files == ["Sources/Core/Core.swift"])
                return root.hasSuffix("/base") ? try before() : now
            }
        }

        @Test
        func `an answer with a line that is no JSON is refused by that reason`() {
            #expect { try Conformed.Finding.all(in: "not JSON\n") } throws: { "\($0)".contains("rule codes conformances gave a line that is no JSON: ") }
        }

        @Test(.hang)
        func `the running rule is asked about the named files of a folder, and refuse with its words`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.tool("rule", "case \"$*\" in *Bad*) echo first >&2; echo second >&2; exit 2 ;; *) echo \"$PWD $CI\"; exit 1 ;; esac")
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(root)
                    let asking = Fleet.Application.Lint.Conformed.asking("rule", in: Environment.read("PATH"))
                    #expect(try await asking(root, ["Sources/A.swift"]) == "\(root) true\n")
                    await #expect(throws: Fleet.Error.process("first second")) { try await asking(root, ["Bad.swift"]) }
                }
            }
            await #expect { try await Fleet.Application.Lint.Steps.pinned.conformances("\(stage.root)/absent", []) } throws: {
                "\($0)".contains("cannot change directory to '\(stage.root)/absent'")
            }
            #expect(try stage.calls.contains("rule codes conformances --json --file Sources/A.swift"))
        }

        @Test(.hang)
        func `where the reasons were not read the types are judged all the same, but for what a reason may excuse`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.tool(
                "rule",
                #"""
                case "$*" in
                *"--reasons .build/no-reasons.json"*) cat .build/no-reasons.json >&2; echo '{"finding":"declared and inferred"}'; echo '{"finding":"possible and missing"}'; exit 1 ;;
                *) echo 'UNMEASURED: the reasons were not read: it is private' >&2; exit 2 ;;
                esac
                """#
            )
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(root)
                    let asking = Fleet.Application.Lint.Conformed.asking("rule", in: Environment.read("PATH"))
                    #expect(try await asking(root, ["Sources/A.swift"]) == "{\"finding\":\"possible and missing\"}\n")
                }
            }
        }

        @Test(.hang)
        func `a conformance that a change leaves out is an error, and one that was missing before is a note`() async throws {
            let fixture = try Fixture(hand: "Core.one()")
            defer { try? fixture.root.delete.recursive() }
            try Files.write(Fixture.source + "public struct Pair {}\n", to: "Sources/Core/Core.swift", in: fixture.checkout)

            let broken = await Self.measured(fixture, now: Self.row("Old") + Self.row("Pair"), before: { () throws(Fleet.Error) in Self.row("Old") })
            #expect(broken.failing == ["error: [conformances] Pair of Core: Hashable is possible and missing, by this change; `rule codes conformances --write` writes it"])
            #expect(broken.notes == ["note: [conformances] Old of Core: Hashable is possible and missing, at origin/main too"])

            let red = await Self.measured(fixture, now: Self.row("Old"), before: { () throws(Fleet.Error) in Self.row("Old") })
            #expect(red.failing.isEmpty)
            #expect(red.notes.count == 1)
        }

        @Test(.hang)
        func `origin/main is judged only where there is a finding, and one that cannot be judged fails nothing`() async throws {
            let fixture = try Fixture(hand: "Core.one()")
            defer { try? fixture.root.delete.recursive() }
            #expect(await Self.measured(fixture, now: Self.row("Pair"), before: { () throws(Fleet.Error) in "" }) == .init())

            try Files.write(Fixture.source + "public struct Pair {}\n", to: "Sources/Core/Core.swift", in: fixture.checkout)
            let clean = await Self.measured(fixture, now: Self.green) { () throws(Fleet.Error) in
                Issue.record("origin/main was judged without a finding")
                return ""
            }
            #expect(clean == .init())

            let unknown = await Self.measured(fixture, now: Self.row("Pair"), before: { () throws(Fleet.Error) in throw .process("it does not build") })
            #expect(unknown.failing.isEmpty)
            #expect(unknown.notes.count == 2)
            #expect(unknown.notes.last?.contains("it does not build") == true)
        }
    }
#endif
