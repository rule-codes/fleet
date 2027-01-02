#if Command
    import Fleet
    import Fleet_Composition
    import Package_Manager_Model
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Fleet.Composition.Absence Tests` {
        @Test func `a member's remotes are the repositories of the organizations that its manifest names by address`() throws {
            try Fixture.dumped { optics in
                #expect(optics.addresses == ["https://github.com/rule-codes/Prisms.git", "https://github.com/apple/swift-nio"])
                #expect(optics.remotes(in: "rule-codes") == ["prisms"])
                #expect(optics.remotes(in: ["rule-codes", "apple"]) == ["prisms", "swift-nio"])
                #expect(optics.address(of: "swift-nio", in: ["rule-codes", "apple"]) == "https://github.com/apple/swift-nio")
                #expect(optics.address(of: "swift-nio", in: ["rule-codes"]) == nil)
            }
        }

        @Test func `what a member takes from an organization and no member is, is absent, in the order of names`() throws {
            try Fixture.dumped { optics in
                var other = optics
                other.name = "prisms"
                #expect(Fleet.Composition.absences(among: [optics], organization: "rule-codes") == [.init(name: "prisms", users: ["optics"])])
                #expect(Fleet.Composition.absences(among: [other, optics], organization: "rule-codes").isEmpty)
                #expect(
                    Fleet.Composition.absences(among: [optics], organizations: ["rule-codes", "apple"]) == [
                        .init(name: "prisms", users: ["optics"]), .init(name: "swift-nio", users: ["optics"]),
                    ]
                )
            }
        }

        @Test(arguments: ["\"https://github.com/o/\"", "\"https://github.com/o/a/b\"", "https://github.com/o/a b", "\"https://github.com/other/a\"", "\"/o/a"])
        func `an address that names no repository of the organization gives none`(_ text: Swift.String) {
            #expect(Fleet.Composition.repositories(of: "o", namedIn: text).isEmpty)
        }
    }
#endif
