#if Command
    import File_System
    import Fleet
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.CI.Command.Source.Record {
        @Suite(.instance) struct Test {
            typealias Record = Fleet.CI.Command.Source.Record

            static let repository = Fleet.Repository.Slug(owner: "rule-codes", name: "example")
            static let revision = "0123456789abcdef0123456789abcdef01234567"
            static let measurer = Swift.String(repeating: "a", count: 64)

            static func temporary() throws -> File.Directory {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-record-tests", key: "", suffix: "")
                return File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-record-tests-"))
            }

            @Test func `the text of counts reads back as the same counts`() {
                let counts = ["comment in source": 2, "raw value access": 0, "forwarder": 17]
                #expect(Record.parse(Record.text(counts)) == counts)
                #expect(Record.parse(Record.text([:])) == [:])
            }

            @Test func `a text that is not a whole record is no counts`() {
                #expect(Record.parse("") == nil)
                #expect(Record.parse("counts\nforwarder\t2") == nil)
                #expect(Record.parse("counts\nforwarder\t-1\n") == nil)
                #expect(Record.parse("counts\nforwarder\ttwo\n") == nil)
                #expect(Record.parse("counts\nforwarder\t1\nforwarder\t2\n") == nil)
                #expect(Record.parse("forwarder\t1\n") == nil)
            }

            @Test func `kept counts are read back for the same commit and measurer only`() throws {
                let tools = try Self.temporary()
                defer { try? tools.delete.recursive() }
                let counts = ["forwarder": 3]
                #expect(Record.counts(of: Self.repository, at: Self.revision, measurer: Self.measurer, in: tools) == nil)
                Record.keep(counts, of: Self.repository, at: Self.revision, measurer: Self.measurer, in: tools)
                #expect(Record.counts(of: Self.repository, at: Self.revision, measurer: Self.measurer, in: tools) == counts)
                let other = Swift.String(repeating: "b", count: 64)
                #expect(Record.counts(of: Self.repository, at: Self.revision, measurer: other, in: tools) == nil)
                let parent = "1123456789abcdef0123456789abcdef01234567"
                #expect(Record.counts(of: Self.repository, at: parent, measurer: Self.measurer, in: tools) == nil)
                #expect(Record.counts(of: Self.repository, under: "leaf", at: Self.revision, measurer: Self.measurer, in: tools) == nil)
                let sibling = Fleet.Repository.Slug(owner: "rule-codes", name: "other")
                #expect(Record.counts(of: sibling, at: Self.revision, measurer: Self.measurer, in: tools) == nil)
            }

            @Test func `without a tools directory nothing is kept`() {
                Record.keep(["forwarder": 1], of: Self.repository, at: Self.revision, measurer: Self.measurer, in: nil)
                #expect(Record.counts(of: Self.repository, at: Self.revision, measurer: Self.measurer, in: nil) == nil)
            }

            @Test func `a rule whose name would break the record is left out of it`() {
                #expect(Record.text(["b": 2, "a": 1, "c\td": 3, "e\nf": 4]) == "counts\na\t1\nb\t2\n")
            }

            @Test func `a line of a record has a rule and a count, and no more`() {
                #expect(Record.parse("counts\na\t1\t2\n") == nil)
                #expect(Record.parse("counts\n\t1\n") == nil)
                #expect(Record.parse("counts\na\n") == nil)
                #expect(Record.parse("counts\na\t0\n") == ["a": 0])
            }

            @Test func `counts that cannot be kept are not, and a record that is no text of counts is not read`() throws {
                let tools = try Self.temporary()
                defer { try? tools.delete.recursive() }
                try Fleet.Application.Compose.make("\(tools)")
                try Fleet.Application.Compose.write("", at: "\(tools)/counts")
                Record.keep(["forwarder": 1], of: Self.repository, at: Self.revision, measurer: Self.measurer, in: tools)
                #expect(Record.counts(of: Self.repository, at: Self.revision, measurer: Self.measurer, in: tools) == nil)
            }

            @Test func `a record whose place is taken by a folder is not kept`() throws {
                let tools = try Self.temporary()
                defer { try? tools.delete.recursive() }
                let name = Record.name(repository: Self.repository, folder: "", revision: Self.revision, measurer: Self.measurer)
                try Fleet.Application.Compose.make("\(tools)/counts/\(name)/inner")
                Record.keep(["forwarder": 1], of: Self.repository, at: Self.revision, measurer: Self.measurer, in: tools)
                #expect(Record.counts(of: Self.repository, at: Self.revision, measurer: Self.measurer, in: tools) == nil)
            }
        }
    }
#endif
