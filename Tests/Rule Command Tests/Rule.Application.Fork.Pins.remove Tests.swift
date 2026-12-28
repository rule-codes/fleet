#if Command && os(Linux)
    import Rule
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Rule_Command

    @Suite struct `Rule.Application.Fork.Pins.remove Tests` {
        typealias Pins = Rule.Application.Fork.Pins

        @Test(.hang)
        func `pins that do not build are taken away with what was built from them, and this is said`() async throws {
            let root = "/tmp/rule-fork-pins-removal-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Rule.Application.Sweep.remove(root) }
            try Rule.Application.Compose.make("\(root)/.build")
            #expect(try Pins(of: root) == .absent)
            try Rule.Application.Compose.write("{}", at: "\(root)/Package.resolved")
            #expect(try Pins(of: root) == .kept)
            let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = root as Swift.String] in
                var pins = Pins.kept
                pins.remove(from: root, after: "error: old")
                #expect(pins == .removed)
            }
            #expect(
                Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self)
                    .contains("the original does not build with the versions its Package.resolved pins (error: old), so it is built once more without that file\n")
            )
            #expect(try Rule.Application.Sweep.Graph.entries(of: root).isEmpty)
        }
    }
#endif
