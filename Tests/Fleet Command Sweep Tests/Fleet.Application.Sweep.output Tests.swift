#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Environment
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.hang) struct `Fleet.Application.Sweep.output Tests` {
        @Test(arguments: [("", false), ("", true), ("earlier=1\n", true)])
        func `outputs are printed, and added to the file the workflow names`(earlier: Swift.String, isNamed: Swift.Bool) async throws {
            let stage = try Fleet.Application.Stage()
            if !earlier.isEmpty { try stage.write(earlier, to: "outputs") }
            let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = stage.root as Swift.String, isNamed = isNamed as Swift.Bool] in
                try Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(root)
                    try Environment.write("GITHUB_OUTPUT", to: isNamed ? "\(root)/outputs" : "")
                    try Fleet.Application.Sweep.output(["a=1", "b=2"])
                }
            }
            #expect(Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self) == "a=1\nb=2\n")
            if isNamed { #expect(try stage.text("outputs") == "\(earlier)a=1\nb=2\n") } else { #expect(try !stage.exists("outputs")) }
        }

        @Test
        func `what is owed is a list of names, and none without its file`() throws {
            let stage = try Fleet.Application.Stage()
            #expect(try Fleet.Application.Sweep.owed("\(stage.root)/owed").isEmpty)
            try stage.write("a b\nc\n", to: "owed")
            #expect(try Fleet.Application.Sweep.owed("\(stage.root)/owed") == ["a", "b", "c"])
        }

        @Test
        func `times are read from their file, and are none without it`() throws {
            let stage = try Fleet.Application.Stage()
            #expect(try Fleet.Application.Sweep.times("\(stage.root)/times.json").seconds.isEmpty)
            try stage.write("{\"a\": 3}", to: "times.json")
            #expect(try Fleet.Application.Sweep.times("\(stage.root)/times.json").seconds == ["a": 3])
            try stage.write("no JSON", to: "times.json")
            #expect(throws: Fleet.Error.self) { try Fleet.Application.Sweep.times("\(stage.root)/times.json") }
        }
    }
#endif
