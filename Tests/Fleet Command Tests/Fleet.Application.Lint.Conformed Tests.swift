#if Command
    import File_System
    import Fleet
    import Git
    import Git_Client
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Lint.Conformed Tests` {
        typealias Conformed = Fleet.Application.Lint.Conformed
        typealias Fixture = `Fleet.Application.Lint.Counted Tests`.Fixture
        typealias Files = Fleet.Application.Lint.Comparison.Test.Fixture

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
