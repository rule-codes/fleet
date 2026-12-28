#if Command
    import Git
    import Fleet
    import Source_Measurement
    import Source_Profile
    import Synchronization
    import Testing

    @testable import Source_Repair

    extension Fleet.Source.Repair.Transaction {
        @Suite struct Test {
            typealias Operation = Fleet.Source.Repair.Operation
            typealias Postcondition = Fleet.Source.Repair.Postcondition

            static func member(
                _ operations: [Operation],
                _ postconditions: [Postcondition] = [],
                refusals: [Fleet.Source.Repair.Refusal] = [],
                subject: Fleet.Source.Subject.Binding = Fixture.subject.binding,
                profile: Fleet.Source.Profile.Digest = Fixture.profile,
                sources: Fleet.Source.Files.Digest = Fixture.sources,
                on memory: Fixture.Memory
            ) -> Fleet.Source.Repair.Transaction.Member {
                .init(
                    plan: .init(
                        subject: Fixture.subject.binding,
                        profile: Fixture.profile,
                        sources: Fixture.sources,
                        operations: operations,
                        refusals: refusals,
                        postconditions: postconditions
                    ),
                    subject: subject,
                    profile: profile,
                    sources: sources,
                    files: memory.disk
                )
            }

            static func apply(_ members: [Fleet.Source.Repair.Transaction.Member]) -> Fleet.Source.Reason? {
                Fixture.reason(Fleet.Source.Repair.Transaction().apply(members))
            }

            static let rewrite = Operation.rewrite(path: "A.swift", expected: Fixture.digest("a"), replacement: Fixture.bytes("new"))

            @Test func `each kind of operation is carried out and its result is checked`() {
                let memory = Fixture.Memory(["A.swift": Fixture.bytes("a"), "B.swift": Fixture.bytes("b"), "C.swift": Fixture.bytes("c")])
                let reason = Self.apply([
                    Self.member(
                        [
                            Self.rewrite,
                            .create(path: "New.swift", contents: Fixture.bytes("n")),
                            .move(from: "B.swift", to: "Moved.swift", expected: Fixture.digest("b")),
                            .delete(path: "C.swift", expected: Fixture.digest("c")),
                        ],
                        [
                            .file(path: "A.swift", digest: Fixture.digest("new")), .file(path: "Moved.swift", digest: Fixture.digest("b")),
                            .absent(path: "B.swift"), .absent(path: "C.swift"),
                        ],
                        on: memory
                    )
                ])
                #expect(reason == nil)
                #expect(memory.texts == ["A.swift": "new", "New.swift": "n", "Moved.swift": "b"])
            }

            @Test(arguments: [
                (Operation.rewrite(path: "B.swift", expected: Fixture.digest("x"), replacement: []), "stale-file", "B.swift"),
                (.rewrite(path: "No.swift", expected: "", replacement: []), "missing", "No.swift"),
                (.create(path: "B.swift", contents: []), "create-collision", "B.swift"),
                (.move(from: "B.swift", to: "C.swift", expected: Fixture.digest("b")), "move-collision", "C.swift"),
                (.move(from: "No.swift", to: "To.swift", expected: ""), "missing", "No.swift"),
                (.move(from: "B.swift", to: "To.swift", expected: Fixture.digest("x")), "stale-file", "B.swift"),
                (.delete(path: "B.swift", expected: Fixture.digest("x")), "stale-file", "B.swift"),
                (.delete(path: "No.swift", expected: ""), "missing", "No.swift"),
                (.rewrite(path: "B.swift", expected: Fixture.digest("b"), replacement: Fixture.bytes("r")), "refused", "write B.swift r"),
                (.create(path: "New.swift", contents: Fixture.bytes("r")), "refused", "write New.swift r"),
                (.move(from: "B.swift", to: "Refused.swift", expected: Fixture.digest("b")), "refused", "move B.swift Refused.swift"),
                (.delete(path: "C.swift", expected: Fixture.digest("c")), "refused", "delete C.swift"),
            ])
            func `an operation that cannot be carried out takes back what was done before it`(
                _ operation: Operation,
                _ code: Swift.String,
                _ detail: Swift.String
            ) {
                let files = ["A.swift": Fixture.bytes("a"), "B.swift": Fixture.bytes("b"), "C.swift": Fixture.bytes("c")]
                let memory = Fixture.Memory(
                    files,
                    refusing: ["write B.swift r", "write New.swift r", "move B.swift Refused.swift", "delete C.swift"]
                )
                #expect(Self.apply([Self.member([Self.rewrite, operation], on: memory)]) == .init(code: code, detail: detail))
                #expect(memory.files.withLock { $0 } == files)
            }

            @Test func `a result that is not the promised one takes back every kind of operation`() {
                let operations: [Operation] = [
                    Self.rewrite, .create(path: "New.swift", contents: Fixture.bytes("n")),
                    .move(from: "B.swift", to: "Moved.swift", expected: Fixture.digest("b")),
                ]
                for (postcondition, detail) in [
                    (Postcondition.file(path: "A.swift", digest: "x"), "digest mismatch at rule-codes/example:A.swift"),
                    (.absent(path: "A.swift"), "file exists at rule-codes/example:A.swift"),
                ] {
                    let memory = Fixture.Memory()
                    #expect(
                        Self.apply([Self.member(operations, [postcondition], on: memory)]) == .init(code: "postcondition", detail: detail)
                    )
                    #expect(memory.texts == ["A.swift": "a", "B.swift": "b"])
                }
                let memory = Fixture.Memory()
                #expect(
                    Self.apply([
                        Self.member([.delete(path: "A.swift", expected: Fixture.digest("a"))], [.file(path: "A.swift", digest: "")], on: memory)
                    ]) == .init(code: "missing", detail: "A.swift")
                )
                #expect(memory.texts == ["A.swift": "a", "B.swift": "b"])
            }

            @Test func `a way back that fails is said together with its cause`() {
                let memory = Fixture.Memory(refusing: ["write A.swift a"])
                #expect(
                    Self.apply([Self.member([Self.rewrite, .create(path: "B.swift", contents: [])], on: memory)])
                        == .init(code: "rollback", detail: "B.swift; rollback: write A.swift a")
                )
            }

            @Test func `a plan made for something else changes nothing`() {
                let memory = Fixture.Memory()
                let other = Fleet.Source.Subject(identity: "other", root: "/", artifacts: []).binding
                #expect(Self.apply([]) == .init(code: "empty-transaction", detail: "no repair subjects"))
                #expect(
                    Self.apply([Self.member([Self.rewrite], subject: other, on: memory)]) == .init(code: "stale-subject", detail: "other")
                )
                #expect(
                    Self.apply([Self.member([Self.rewrite], profile: .init("p"), on: memory)]) == .init(code: "stale-profile", detail: "p")
                )
                #expect(
                    Self.apply([Self.member([Self.rewrite], sources: .init("s"), on: memory)]) == .init(code: "stale-sources", detail: "s")
                )
                #expect(
                    Self.apply([Self.member([Self.rewrite], refusals: [.init(.init(code: "c", detail: "d"))], on: memory)])
                        == .init(code: "repair-refusal", detail: "d")
                )
                #expect(
                    Self.apply([Self.member([Self.rewrite, .create(path: "A.swift", contents: [])], on: memory)])
                        == .init(code: "path-collision", detail: "A.swift")
                )
                #expect(
                    Self.apply([Self.member([Self.rewrite], on: memory), Self.member([], on: memory)])
                        == .init(code: "duplicate-subject", detail: "rule-codes/example")
                )
                #expect(memory.log.withLock { $0 }.isEmpty)
            }
        }
    }
#endif
