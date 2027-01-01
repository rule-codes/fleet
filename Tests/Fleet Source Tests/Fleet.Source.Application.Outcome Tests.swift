#if Command
    import Byte
    import Fleet
    import Git
    import Lint_Check_Repair
    import Testing

    @testable import Fleet_Source

    @Suite(.tested)
    struct `Fleet.Source.Application.Outcome Tests` {
        @Test
        func `every operation has the state it must leave behind`() throws {
            func bytes(_ text: Swift.String) -> [Byte] { [Byte](utf8: text) }
            let folder = try Folder()
            let (moved, new, gone, old) = (try folder.digest("m").hex, try folder.digest("n").hex, try folder.digest("g").hex, try folder.digest("o").hex)
            let outcome = Fleet.Source.Application.Outcome(
                from: ["A.swift": bytes("m"), "B.swift": bytes("g"), "C.swift": bytes("o"), "D.swift": bytes("same")],
                to: ["C.swift": bytes("n"), "D.swift": bytes("same"), "E.swift": bytes("m"), "F.swift": bytes("n")]
            )
            #expect(
                outcome.operations == [
                    .move(from: "A.swift", to: "E.swift", expected: moved), .delete(path: "B.swift", expected: gone),
                    .rewrite(path: "C.swift", expected: old, replacement: bytes("n")), .create(path: "F.swift", contents: bytes("n")),
                ]
            )
            #expect(
                outcome.postconditions == [
                    .absent(path: "A.swift"), .file(path: "E.swift", digest: moved), .absent(path: "B.swift"), .file(path: "C.swift", digest: new),
                    .file(path: "F.swift", digest: new),
                ]
            )
        }
    }
#endif
