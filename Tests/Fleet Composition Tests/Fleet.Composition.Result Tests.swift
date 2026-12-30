#if Command
    import Fleet
    import Fleet_Composition
    import JSON
    import Testing

    @Suite struct `Fleet.Composition.Result Tests` {
        typealias Result = Fleet.Composition.Result

        @Test func `a result without a commit is written with an empty one, and read back without`() throws {
            let result = Result(name: "optics", sha: nil, platform: "linux", state: .notrun, detail: "", tests: nil)
            let form = #"{"name":"optics","sha":"","platform":"linux","state":"notrun","detail":"","tests":null}"#
            #expect(try Result.serialize(result).serialize() == form)
            #expect(try Result(jsonString: form) == result)
        }

        @Test func `a state that is none is refused by name`() {
            #expect(throws: JSON.Error.typeMismatch(expected: "a state", got: "blue")) {
                try Result(jsonString: #"{"name":"optics","sha":"","platform":"linux","state":"blue","detail":""}"#)
            }
        }

        @Test func `the shape of a result names every member, and only the number of tests may be left out`() {
            let texts = ["name", "sha", "platform", "state", "detail"].map { JSON.Shape.Member(key: $0, shape: .string, isRequired: true) }
            #expect(Result.shape == .object(texts + [.init(key: "tests", shape: .optional(.integer), isRequired: false)]))
        }
    }
#endif
