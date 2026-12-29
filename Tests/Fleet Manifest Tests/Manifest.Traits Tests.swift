#if Command
    import Package
    import Testing

    @testable import Fleet_Manifest

    extension Manifest.Traits {
        @Suite struct Test {
            static func requirement(_ traits: Swift::Set<Swift::String>, isNamed: Swift::Bool = false) -> Requirement {
                .init(product: .init(_unchecked: "Byte"), target: "Sample", traits: traits, isNamed: isNamed)
            }

            static func traits(_ required: [Requirement], unneeded: [Swift::String] = [], identity: Swift::String = "Byte") -> Manifest.Traits {
                .init(dependencies: [.init(identity: identity, required: required, unneeded: unneeded)])
            }

            static let needing = traits([requirement(["B", "C"])], unneeded: ["Old"])

            @Test func `a dependency is found by its identity in any case`() {
                #expect(Self.needing.dependency("BYTE")?.identity == "byte")
                #expect(Self.needing.dependency("text") == nil)
            }

            @Test func `a requirement is met by one of its traits, or where the target names it`() {
                #expect(Self.requirement(["B", "C"]).isMet(by: ["C"]))
                #expect(!Self.requirement(["B", "C"]).isMet(by: ["D"]))
                #expect(Self.requirement(["B"], isNamed: true).isMet(by: []))
                let dependency = Dependency(identity: "byte", required: [Self.requirement(["B"]), Self.requirement(["C"])], unneeded: [])
                #expect(dependency.unmet(["B"]) == [Self.requirement(["C"])])
            }

            @Test func `a repair takes away what is unneeded and adds the first trait of what is unmet, once`() {
                let dependency = Dependency(
                    identity: "byte",
                    required: [Self.requirement(["C", "B"]), Self.requirement(["B"]), Self.requirement([])],
                    unneeded: ["Old"]
                )
                #expect(dependency.repaired(["Old", "A"]) == ["A", "B"])
                #expect(dependency.repaired(["C"]) == ["C", "B"])
            }

            @Test(arguments: [
                (".package(url: \"https://a.b/Byte.git\", branch: \"main\")", ".package(url: \"https://a.b/Byte.git\", branch: \"main\", traits: [\"default\", \"B\"])"),
                (".package(path: \"../byte\" )", ".package(path: \"../byte\", traits: [\"default\", \"B\"] )"),
                (".package(id: \"rule.byte\", from: \"1.0.0\")", ".package(id: \"rule.byte\", from: \"1.0.0\", traits: [\"default\", \"B\"])"),
                (".package(x, url: \"a/byte\")", ".package(x, url: \"a/byte\", traits: [\"default\", \"B\"])"),
                (".package(url: \"a/byte\", traits: [\"Old\"], from: x)", ".package(url: \"a/byte\", traits: [\"B\"], from: x)"),
                (
                    ".package(url: \"é/byte\", traits: [ .defaults, .trait(name: \"A\"), \"Old\" ] )",
                    ".package(url: \"é/byte\", traits: [.defaults, .trait(name: \"A\"), \"B\"] )"
                ),
            ])
            func `the traits of a manifest are written as the repair says, and the rest stays`(source: Swift::String, repaired: Swift::String) {
                let other = ".package(url: \"a/text\", branch: \"main\")"
                let written = Self.needing.written(into: "[\(source), \(other), \(source)]")
                #expect(written.text == "[\(repaired), \(other), \(repaired)]")
                #expect(written.changes.map(\.identity) == ["byte", "byte"])
                #expect(written.changes.map(\.added) == [["B"], ["B"]])
                let removed = source.contains("Old") ? ["Old"] : []
                #expect(written.changes.map(\.removed) == [removed, removed])
            }

            @Test(arguments: [
                ".package(url: \"a/byte\", traits: [\"C\"])",
                ".package(url: \"a/byte\", traits: all)",
                ".package(url: \"a/byte\", traits: [name, \"Old\"])",
                ".package(url: \"a/byte\", traits: [.other(name: \"Old\")])",
                ".package(url: \"a/byte\", traits: [.trait(named: \"Old\")])",
                ".package(url: \"a/byte\", traits: [.trait(name: old)])",
                ".package(url: \"a/byte\", traits: [Some.defaults])",
                ".package(url: \"a/byte\", traits: [.others])",
                ".package(url: \"/\")",
                ".package(url: address)",
                ".package(name: \"byte\")",
                ".library(url: \"a/byte\")",
                "package(url: \"a/byte\")",
            ])
            func `a dependency that is right already or cannot be read stays as it is`(source: Swift::String) {
                let written = Self.needing.written(into: source)
                #expect(written.text == source)
                #expect(written.changes.isEmpty)
            }

            @Test func `a repair within a list that is itself repaired does not end the process`() {
                let inner = ".package(url: \"a/byte\", traits: [\"Old\", \"OldAndLongerThanTheRest\"])"
                let traits = Self.traits([Self.requirement(["B"])], unneeded: ["Old", "OldAndLongerThanTheRest"])
                let written = traits.written(into: ".package(url: \"a/byte\", traits: [\"Old\", .trait(name: \"A\", of: \(inner))])")
                #expect(written.text == ".package(url: \"a/byte\", traits: [.trait(name: \"A\", of: \(inner)), \"B\"])")
            }
        }
    }
#endif
