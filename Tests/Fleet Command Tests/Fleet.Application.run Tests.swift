#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Policy
    import Fleet_Sweep
    import Lint
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Policy {
        static var madeUp: Fleet.Policy {
            var policy = Fleet.Policy.tested
            let one = Swift.Array((policy.bundles { _ in nil }["rule"] ?? []).prefix(1))
            policy.bundles = { _ in ["rule": one] }
            policy.words = [.init(meaning: "A made-up meaning", word: "`acme`")]
            policy.definitions = []
            policy.binary = .init(repository: .init(owner: "acme", name: "tool"), product: .init(_unchecked: "tool"))
            return policy
        }
    }

    @Suite(.instance) struct `Fleet.Application.run Tests` {
        @Test(.hang)
        func `the command says the words of the policy it is run under`() async throws {
            let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                await Fleet.Instance.$current.withValue(.tested) {
                    await Fleet.Application.run(under: .madeUp, arguments: ["tool", "codes", "words"])
                }
            }
            let out = Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self)
            #expect(out == "A made-up meaning: `acme`\n")
        }

        @Test(.hang)
        func `started as the runner, the command lists the rules of the policy it is run under`() async throws {
            let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                await Fleet.Instance.$current.withValue(.tested) {
                    await Fleet.Application.run(under: .madeUp, arguments: ["swift-linter", "--catalog", "rule"])
                }
            }
            let out = Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self)
            #expect(out.hasPrefix("bundle rule: 1 rules\n"))
        }

        @Test(.hang)
        func `the address the binary is released at follows the policy's repository`() {
            Fleet.Policy.$current.withValue(.madeUp) {
                #expect(Fleet.Application.Version.Release.location == "https://github.com/acme/tool/releases/download/build")
                #expect(Fleet.Application.Sweep.Build().repository == "acme/tool")
                #expect(Fleet.Application.Sweep.Build().into == "out/tool")
            }
        }

        @Test(.hang, .bug("https://github.com/rule-codes/Issues/issues/442"))
        func `a change in the engine alone gives an instance's lint rules another id`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("// rules\n", to: "instance/Sources/Rules/Rules.swift")
            try stage.write("// manifest\n", to: "instance/Package.swift")
            try stage.write("// first\n", to: "remote/o/fleet/Sources/Fleet Source/Engine.swift")
            try stage.write("// manifest\n", to: "remote/o/fleet/Package.swift")
            let first = try await stage.repository("remote/o/fleet")
            func pin(_ revision: Swift.String) -> Swift.String {
                #"{"pins":[{"identity":"fleet","location":"https://github.com/o/fleet","state":{"branch":"main","revision":""# + revision + #""}}]}"#
            }
            try stage.write(pin(first), to: "instance/Package.resolved")
            let one = try await stage.repository("instance")
            try stage.write("// second\n", to: "remote/o/fleet/Sources/Fleet Source/Engine.swift")
            let second = try await stage.repository("remote/o/fleet")
            try stage.write(pin(second), to: "instance/Package.resolved")
            let two = try await stage.repository("instance")
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String, one = one as Swift.String, two = two as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(
                        root,
                        ["GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "url.file://\(root)/remote/.insteadOf", "GIT_CONFIG_VALUE_0": "https://github.com/"]
                    )
                    var ids: [Swift.String] = []
                    for (number, commit) in [one, two].enumerated() {
                        let bare = "\(root)/bare-\(number)"
                        let made = try await Fleet.Application.Sweep.Lint.run(["git", "clone", "-q", "--bare", "\(root)/instance", bare])
                        #expect(made.code == 0)
                        let listing = try await Fleet.Application.Version.listing(
                            at: commit,
                            in: bare,
                            engine: "fleet",
                            until: Swift.ContinuousClock.now + .seconds(60)
                        )
                        #expect(listing.contains("\tSources/Rules/Rules.swift\n"))
                        #expect(listing.contains("\tSources/Fleet Source/Engine.swift\n"))
                        ids.append(Fleet.Sweep.Lint.Identity.id(listing: listing, revisions: [:], rules: ["Sources/Rules"]))
                    }
                    #expect(ids.count == 2 && ids.first != ids.last)
                }
            }
        }
    }
#endif
