#if Command
    import Fleet
    import Fleet_Test_Support
    import Testing
    import Version

    @testable import Fleet_Command

    extension Fleet.Application.Readme {
        @Suite(.instance) struct Newest {
            static let record = """
                [{"repository": "rule-codes/Store", "tag": {"name": "0.2.0", "head": "0000000000000000000000000000000000000000"}},
                 {"repository": "rule-codes/leaf", "tag": null}]
                """

            @Test
            func `the newest version of a package is the one census records, and a package without one has none`() throws {
                typealias Readme = Fleet.Application.Readme
                #expect(try Readme.newest(of: .init(owner: "rule-codes", name: "store"), in: Self.record) == Version.Semantic(major: 0, minor: 2, patch: 0))
                #expect(try Readme.newest(of: .init(owner: "rule-codes", name: "leaf"), in: Self.record) == nil)
                #expect(try Readme.newest(of: .init(owner: "rule-codes", name: "absent"), in: Self.record) == nil)
            }

            @Test
            func `a record that cannot be read is an error, not a package without a version`() {
                #expect(throws: Fleet::Fleet.Error.self) { try Fleet.Application.Readme.newest(of: .init(owner: "rule-codes", name: "store"), in: "<html>") }
            }
        }
    }
#endif
