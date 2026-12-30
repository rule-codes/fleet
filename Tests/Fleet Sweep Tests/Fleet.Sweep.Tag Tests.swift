#if Command
    import Git
    import Fleet
    import Fleet_Sweep
    import Testing

    @Suite struct `Fleet.Sweep.Tag Tests` {
        static let a = Git.Object.ID(rawValue: Swift.String(repeating: "a", count: 40))!
        static let b = Git.Object.ID(rawValue: Swift.String(repeating: "b", count: 40))!
        static let c = Git.Object.ID(rawValue: Swift.String(repeating: "c", count: 40))!

        @Test func `the latest tag is the highest version, not the last line, and a tag object gives its commit`() {
            let listing = """
                \(Self.a)\trefs/tags/0.10.0
                \(Self.b)\trefs/tags/0.10.0^{}
                \(Self.c)\trefs/tags/0.9.0
                """
            #expect(Fleet.Sweep.Tag.latest(in: listing) == .init(name: "0.10.0", head: Self.b))
        }

        @Test func `a tag that is no version, and a version before its release, is no baseline`() {
            let listing = """
                \(Self.a)\trefs/tags/build
                \(Self.b)\trefs/tags/1.0.0-beta.1
                \(Self.c)\trefs/tags/0.1.0
                """
            #expect(Fleet.Sweep.Tag.latest(in: listing) == .init(name: "0.1.0", head: Self.c))
            #expect(Fleet.Sweep.Tag.latest(in: "\(Self.a)\trefs/tags/build") == nil)
            #expect(Fleet.Sweep.Tag.latest(in: "") == nil)
        }

        @Test func `the tags census holds are read from its readiness by repository, and an answer without them holds none`() {
            let ready = #"[{"repository": "Stack/Box", "tag": {"name": "0.1.0", "head": "\#(Self.a)"}}, {"repository": "stack/bare", "tag": null}, {"repository": "stack/old"}]"#
            #expect(Fleet.Sweep.Tag.held(in: ready) == ["stack/box": .init(name: "0.1.0", head: Self.a)])
            #expect(Fleet.Sweep.Tag.held(in: "no answer") == [:])
        }
    }

    extension `Fleet.Sweep.Tag Tests` {
        @Test func `a line that names no tag or no commit is passed over`() {
            let listing = "\(Self.a)\trefs/heads/main\nnone\trefs/tags/1.0.0\n\(Self.a)\n\(Self.b)\trefs/tags/0.1.0"
            #expect(Fleet.Sweep.Tag.tags(in: listing) == [.init(name: "0.1.0", head: Self.b)])
        }

        @Test func `a tag object gives its commit whichever line comes first`() {
            let lines = ["\(Self.b)\trefs/tags/1.0.0^{}", "\(Self.a)\trefs/tags/1.0.0"]
            #expect(Fleet.Sweep.Tag.tags(in: lines.joined(separator: "\n")) == [.init(name: "1.0.0", head: Self.b)])
        }

        @Test func `readiness may stand under a name, and a tag without a commit holds none`() {
            let row = #"{"repository": "a/b", "tag": {"name": "0.1.0", "head": "\#(Self.a)"}}"#
            #expect(Fleet.Sweep.Tag.held(in: #"{"ready": [\#(row), {"repository": "a/c", "tag": {"name": "1", "head": "x"}}]}"#) == ["a/b": .init(name: "0.1.0", head: Self.a)])
            #expect(Fleet.Sweep.Tag.held(in: "{}").isEmpty)
        }
    }
#endif
