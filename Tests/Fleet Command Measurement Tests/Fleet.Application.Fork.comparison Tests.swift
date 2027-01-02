#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Fork {
        @Suite(.instance, .hang) struct Test {
            typealias Fork = Fleet.Application.Fork

            static func said(_ body: () async throws(Fleet.Error) -> JSON) async -> Swift.String {
                do throws(Fleet.Error) { return try await body().serialize() } catch { return "\(error)" }
            }

            @Test
            func `a comparison is that of the version the fork matches, and any other is refused`() async throws {
                let stage = try Fleet.Application.Stage()
                let platform = Fleet.Application.Compose.platformName
                let text = #"{"version":"1.0.0","builds":[{"platform":"\#(platform)","before":{"state":"green"}}]}"#
                try stage.write(text, to: "comparison.json")
                try stage.write("none", to: "torn.json")
                let file = "\(stage.root)/comparison.json"
                func said(_ repository: Swift.String, _ version: Swift.String, _ file: Swift.String) async -> Swift.String {
                    await Self.said { () async throws(Fleet.Error) in try await Fork.comparison(of: repository, matching: version, at: file) }
                }
                #expect(await said("rule-forks/m", "1.0.0", file) == text)
                #expect(await said("rule-forks/m", "2.0.0", file) == "census's comparison of rule-forks/m is with version 1.0.0, and the fork matches 2.0.0")
                #expect(await said("m", "1.0.0", file) == "m is not owner/name")
                #expect(await said("rule-forks/m", "1.0.0", "\(stage.root)/torn.json").hasPrefix("census's comparison of rule-forks/m is no JSON: "))
                #expect(await Fork.compiles("rule-forks/m", matching: "1.0.0", comparison: file))
                let other = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [file = file as Swift.String] in
                    await Fleet.Instance.$current.withValue(.tested) {
                        #expect(await !Fork.compiles("rule-forks/m", matching: "2.0.0", comparison: file))
                    }
                }
                #expect(
                    Swift.String(decoding: try #require(other).standardOutputContent, as: Swift.UTF8.self)
                        == "rule codes fork: census's comparison of rule-forks/m is with version 1.0.0, and the fork matches 2.0.0; whether the original compiles is seen here\n"
                )
            }

            @Test
            func `an original that does not compile is named by its own first error`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", "echo 'Working copy of https://x/a resolved at main (abc)'; [ -e broken ] || exit 0; echo \"$PWD/Sources/A.swift:3:1: error: no such type\"; exit 1")
                let told = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = stage.root as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        try Fleet.Application.Stage.enter(root)
                        try Fleet.Application.Compose.make("\(root)/m")
                        #expect(try await Fork.failure(of: "\(root)/m", log: "\(root)/m.log") == nil)
                        #expect(try await Fork.uncompiled("\(root)/m", log: "\(root)/m.log") == nil)
                        try Fleet.Application.Compose.write("", at: "\(root)/m/broken")
                        #expect(try await Fork.uncompiled("\(root)/m", log: "\(root)/m.log") == "Sources/A.swift:3:1: error: no such type")
                    }
                }
                let line = "Working copy of https://x/a resolved at main (abc)\n"
                #expect(Swift.String(decoding: try #require(told).standardOutputContent, as: Swift.UTF8.self) == line + line + line)
            }
        }
    }
#endif
