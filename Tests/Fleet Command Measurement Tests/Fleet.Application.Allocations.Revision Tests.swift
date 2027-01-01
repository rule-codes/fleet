#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Allocations.Revision Tests` {
        typealias Revision = Fleet.Application.Allocations.Revision

        @Test
        func `a file of pins without the package, its commit or JSON gives no revision`() {
            #expect(Revision.pinned("not json", identity: "kit") == nil)
            #expect(Revision.pinned("{}", identity: "kit") == nil)
            #expect(Revision.pinned(#"{"pins": [{"identity": "Kit", "state": {"branch": "main"}}]}"#, identity: "kit") == nil)
            #expect(Revision.pinned(#"{"pins": [{"identity": "Kit", "state": {"revision": "a1"}}]}"#, identity: "kit") == .init(commit: "a1", uncommitted: nil))
        }

        @Test
        func `a revision tells of uncommitted changes only where they are known`() {
            #expect(Revision(commit: "a1", uncommitted: false).text == "at a1")
            #expect(Revision(commit: "a1", uncommitted: nil).fields.map(\.0) == ["commit"])
            #expect(Revision(commit: "a1", uncommitted: false).fields.map(\.0) == ["commit", "uncommitted"])
        }
    }
#endif
