#if Command && !os(Windows)
    import JSON
    import Rule
    import Testing

    @testable import Rule_Command

    extension Rule.Application.Fork {
        @Suite(.timeLimit(.minutes(5))) struct Test {
            typealias Fork = Rule.Application.Fork

            static func said(_ body: () async throws(Rule.Error) -> JSON) async -> Swift.String {
                do throws(Rule.Error) { return try await body().serialize() } catch { return "\(error)" }
            }

            @Test
            func `a comparison is that of the version the fork matches, and any other is refused`() async throws {
                let stage = try Rule.Application.Stage()
                let platform = Rule.Application.Compose.platformName
                let text = #"{"version":"1.0.0","builds":[{"platform":"\#(platform)","before":{"state":"green"}}]}"#
                try stage.write(text, to: "comparison.json")
                try stage.write("none", to: "torn.json")
                let file = "\(stage.root)/comparison.json"
                func said(_ repository: Swift.String, _ version: Swift.String, _ file: Swift.String) async -> Swift.String {
                    await Self.said { () async throws(Rule.Error) in try await Fork.comparison(of: repository, matching: version, at: file) }
                }
                #expect(await said("rule-forks/m", "1.0.0", file) == text)
                #expect(await said("rule-forks/m", "2.0.0", file) == "census's comparison of rule-forks/m is with version 1.0.0, and the fork matches 2.0.0")
                #expect(await said("m", "1.0.0", file) == "m is not owner/name")
                #expect(await said("rule-forks/m", "1.0.0", "\(stage.root)/torn.json").hasPrefix("census's comparison of rule-forks/m is no JSON: "))
                #expect(await Fork.compiles("rule-forks/m", matching: "1.0.0", comparison: file))
                #expect(await !Fork.compiles("rule-forks/m", matching: "2.0.0", comparison: file))
            }

            @Test
            func `an original that does not compile is named by its own first error`() async throws {
                let stage = try Rule.Application.Stage()
                try stage.tool("swift", "[ -e broken ] || exit 0; echo \"$PWD/Sources/A.swift:3:1: error: no such type\"; exit 1")
                await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                    try Rule.Application.Stage.enter(root)
                    try Rule.Application.Compose.make("\(root)/m")
                    #expect(try await Fork.failure(of: "\(root)/m", log: "\(root)/m.log") == nil)
                    #expect(try await Fork.uncompiled("\(root)/m", log: "\(root)/m.log") == nil)
                    try Rule.Application.Compose.write("", at: "\(root)/m/broken")
                    #expect(try await Fork.uncompiled("\(root)/m", log: "\(root)/m.log") == "Sources/A.swift:3:1: error: no such type")
                }
            }
        }
    }
#endif
