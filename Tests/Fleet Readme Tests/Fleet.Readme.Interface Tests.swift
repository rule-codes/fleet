#if Command
    import Fleet
    import Fleet_Laws
    import Fleet_Readme
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Fleet.Readme.Interface Tests` {
        typealias Interface = Fleet.Readme.Interface

        @Test func `a record that is no JSON, or holds no symbols, is refused with the reason`() {
            #expect(throws: Fleet.Error.configuration("the interface record holds no symbols array")) { try Interface(json: "{}") }
            #expect(throws: Fleet.Error.self) { try Interface(json: "no json") }
        }

        @Test func `what a record leaves out is empty`() throws {
            let nameless = Interface.Module(name: "", symbols: [.init(kind: "", name: "")])
            #expect(try Interface(json: #"{"symbols":[{}]}"#) == .init(sha: nil, modules: [nameless]))
            #expect(try Interface(json: #"{"modules":[{"symbols":[{}]},{"module":"A"}]}"#) == .init(sha: nil, modules: [nameless, .init(name: "A", symbols: [])]))
        }

        @Test func `the record of a package stands at its address`() {
            #expect(Interface.location(of: .init(owner: "rule-codes", name: "text")) == "https://rule.codes/packages/rule-codes/text/interface.json")
        }

        @Test func `a module that shows no type has no heading`() {
            let interface = Interface(
                sha: nil,
                modules: [.init(name: "A", symbols: [.init(kind: "func", name: "f()")]), .init(name: "B", symbols: [.init(kind: "macro", name: "M")])]
            )
            func render(_ modules: [Interface.Module]) -> Swift.String {
                Fleet.Readme.render(
                    repository: .init(owner: "o", name: "p"),
                    row: nil,
                    manifest: .init(),
                    interface: .init(sha: nil, modules: modules),
                    laws: .init()
                )
            }
            #expect(render(interface.modules).hasSuffix("\n## Interface\n\n### B\n\n- `M` (macro)\n"))
            #expect(!render([interface.modules[0]]).contains("## Interface"))
        }
    }
#endif
