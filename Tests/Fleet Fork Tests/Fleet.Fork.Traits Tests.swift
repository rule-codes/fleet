#if Command
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Fork

    @Suite struct `Fleet.Fork.Traits Tests` {
        typealias Traits = Fleet.Fork.Traits

        static let dump = """
            {"traits": [
                {"name": "default", "enabledTraits": ["Usual"]}, {"name": "Usual", "enabledTraits": ["Deep"]}, {"name": "Deep", "enabledTraits": []},
                {"name": "Unstable", "enabledTraits": []}, {"name": "Setting", "enabledTraits": []}, {"name": "Edge", "enabledTraits": []},
                {"name": "Idle", "enabledTraits": []}
            ], "targets": [
                {"type": "regular", "dependencies": [{"product": ["A", "a", null, {"traits": ["Idle"]}]}]},
                {"type": "test", "dependencies": [{"product": ["A", "a", null, {"traits": ["Edge"]}]}],
                 "settings": [{"condition": {"traits": ["Setting"]}, "kind": {"define": {"_0": "X"}}}]}
            ]}
            """

        @Test func `a trait that is off by default and that a test target asks for is tried, and no other`() throws {
            let source = "#if UnstableOther || (Unstable && compiler(>=6.4))\n#elseif Usual\n#endif\nlet a = Idle\n"
            let traits = Traits(dump: try JSON.parse(Self.dump), tests: [source])
            #expect(traits.enabled == ["Deep", "Usual"])
            #expect(traits.off == ["Edge", "Idle", "Setting", "Unstable"])
            #expect(traits.tested == ["Edge", "Setting", "Unstable"])
            #expect(traits.enabling(["Unstable"]).contains(#".default(enabledTraits: ["Deep", "Usual", "Unstable"])"#))
        }

        @Test func `a package without traits has none to try`() throws {
            let traits = Traits(dump: try JSON.parse(#"{"traits": [], "targets": [{"type": "test"}]}"#), tests: ["#if DEBUG\n#endif"])
            #expect(!traits.isDeclared)
            #expect(traits.off.isEmpty && traits.tested.isEmpty)
        }

        @Test func `a word is a condition only on a line of a condition, and what a function asks is none`() {
            #expect(Traits.conditions(in: "    #if canImport(Alpha) && !Beta\n#else\nGamma\n#if os(Linux)") == ["Beta"])
        }
    }
#endif
