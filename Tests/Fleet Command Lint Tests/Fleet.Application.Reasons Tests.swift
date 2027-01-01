#if Command
    import Fleet_Command_Test_Support
    import Source_Identity
    import Fleet
    import Fleet_Reason
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Reasons Tests` {
        @Test func `a command reads its own claims, and an absent default file holds no reasons`() throws {
            let root = "/tmp/rule-reasons-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(root) }
            try Fleet.Application.Compose.make("\(root)/Tests/Fixtures")
            #expect(try Fleet.Application.Reasons.read(Fleet::Fleet.Reason.file, in: root, claims: Fleet::Fleet.Reason.Claim.traps).isEmpty)
            #expect(throws: Fleet::Fleet.Error.self) {
                try Fleet.Application.Reasons.read("other.json", in: root, claims: Fleet::Fleet.Reason.Claim.traps)
            }
            let text = """
                [{"place": "p", "digest": "ab", "claim": "safe", "reason": "r", "writer": 1},
                 {"place": "q", "digest": "cd", "claim": "lock", "reason": "s", "writer": 1}]
                """
            try Fleet.Application.Compose.write(text, at: "\(root)/\(Fleet::Fleet.Reason.file)")
            let read = try Fleet.Application.Reasons.read(Fleet::Fleet.Reason.file, in: root, claims: Fleet::Fleet.Reason.Claim.traps)
            #expect(read.map(\.text) == ["r"])
            #expect(
                Fleet.Application.Reasons.lines(.init(read, at: [.init(name: "p", digest: "ab")]), json: false)
                    == ["reasons that count: 1; that do not: 0"]
            )
        }

        @Test func `a file is read by its own path, and a reason whose code changed is printed with its cause`() throws {
            let root = "/tmp/rule-reasons-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(root) }
            try Fleet.Application.Compose.make(root)
            try Fleet.Application.Compose.write(#"[{"place": "p", "digest": "ab", "claim": "safe", "reason": "r", "writer": 1}]"#, at: "\(root)/own.json")
            let read = try Fleet.Application.Reasons.read("\(root)/own.json", in: "/elsewhere", claims: Fleet::Fleet.Reason.Claim.traps)
            let judged = Fleet::Fleet.Reason.Judged(read, at: [.init(name: "p", digest: "cd")])
            #expect(
                Fleet.Application.Reasons.lines(judged, json: false) == [
                    "reason that does not count\tp\tab\tits code changed or is gone\tr",
                    "reasons that count: 0; that do not: 1 (1: its code changed or is gone)",
                ]
            )
            #expect(
                Fleet.Application.Reasons.lines(judged, json: true) == [
                    #"{"state":"reason that does not count","place":"p","digest":"ab","cause":"its code changed or is gone","reason":"r"}"#,
                    #"{"reasons that count":0,"reasons that do not count":1}"#,
                ]
            )
        }

        #if !os(Windows)
            @Test func `the state of an issue is asked of GitHub`() async throws {
                let scene = try Scene()
                defer { scene.remove() }
                try await scene.program("gh", "case \"$*\" in *issues/7*) echo closed ;; *) echo open ;; esac")
                await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                    try scene.enter()
                    func fault(_ text: Swift.String) async throws -> Swift.String? {
                        await Fleet.Application.Reasons.fault(in: .init(place: .init(name: "p", digest: "ab"), claim: .toolchain, text: text, writer: try #require(.init(1))))
                    }
                    #expect(try await fault("rule-codes/toolchain-issues#139") == nil)
                    #expect(try await fault("rule-codes/toolchain-issues#7") == "its reason names rule-codes/toolchain-issues#7, which is no open issue")
                }
            }
        #endif

        @Test(arguments: [
            ("a compiler fault: rule-codes/toolchain-issues#139", nil),
            ("a compiler fault: https://github.com/rule-codes/toolchain-issues/issues/139", nil),
            ("a compiler fault: rule-codes/toolchain-issues#7", "its reason names rule-codes/toolchain-issues#7, which is no open issue"),
            ("a compiler fault: rule-codes/toolchain-issues#8", nil),
            ("a compiler fault", "its reason names no issue as owner/name#number or its URL"),
        ]) func `a reason that waits on an issue stands until the issue is closed`(_ text: Swift.String, _ fault: Swift.String?) async throws {
            let reason = Fleet::Fleet.Reason(place: .init(name: "p", digest: "ab"), claim: .toolchain, text: text, writer: try #require(.init(1)))
            let found = await Fleet.Application.Reasons.fault(in: reason) { issue in
                switch issue.number {
                case "139": .open
                case "7": .closed
                default: .unread
                }
            }
            #expect(found == fault)
        }
    }
#endif
