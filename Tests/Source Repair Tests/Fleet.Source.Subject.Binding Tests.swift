#if Command
    import JSON
    import NIST_FIPS_180
    import Fleet
    import Source_Measurement
    import Testing

    @testable import Source_Repair

    extension Fleet.Source.Subject.Binding {
        @Suite struct Test {
            static let hex = Swift.String(repeating: "0a", count: 32)

            @Test func `a binding is written as its identity and its digest, and read back`() throws {
                let binding = Fleet.Source.Subject.Binding(identity: "a/b", digest: try #require(.init(hex: Self.hex)))
                let json = try Fleet.Source.Subject.Binding.serialize(binding).serialize(keys: .sorted)
                #expect(json == #"{"digest":"\#(Self.hex)","identity":"a/b"}"#)
                #expect(try Fleet.Source.Subject.Binding(json: JSON.parse(json)) == binding)
            }

            @Test func `the shape is an object of two texts`() {
                guard case .object(let members) = Fleet.Source.Subject.Binding.coder.shape else {
                    Issue.record("the shape is no object")
                    return
                }
                #expect(members.map(\.key) == ["identity", "digest"])
                #expect(members.map(\.shape) == [.string, .string])
            }

            @Test func `a digest that is no hex text is refused`() {
                #expect(throws: JSON.Error.self) {
                    try Fleet.Source.Subject.Binding(json: JSON.parse(#"{"digest":"xyz","identity":"a/b"}"#))
                }
            }

            @Test func `a binding follows the contents of the subject`() throws {
                let other = Fleet.Source.Subject(identity: Fixture.subject.identity, root: "/repo", artifacts: [])
                let followed = try other.binding
                let fixture = try Fixture.subject.binding
                #expect(followed.identity == fixture.identity)
                #expect(followed != fixture)
            }
        }
    }
#endif
