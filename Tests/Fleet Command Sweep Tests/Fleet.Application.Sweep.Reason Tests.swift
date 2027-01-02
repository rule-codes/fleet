#if Command
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Reason {
        @Suite(.instance) struct Test {
            @Test
            func `a folder gives its results files by name, and a folder that does not exist gives none`() throws {
                let root = "/tmp/rule-reason-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
                defer { Fleet.Application.Sweep.remove(root) }
                try Fleet.Application.Allocations.create(root)
                for name in ["results-2.jsonl", "results-1.jsonl", "timing-1.json", "plan.json"] {
                    try Fleet.Application.Rename.write("", to: Fleet.Application.Compose.path("\(root)/\(name)"))
                }
                let files = try Fleet.Application.Sweep.Reason.files(["a.jsonl", "\(root)/", "\(root)/missing/"])
                #expect(files == ["a.jsonl", "\(root)/results-1.jsonl", "\(root)/results-2.jsonl"])
            }

            #if !os(Windows)
                static func result(_ name: Swift.String, _ state: Swift.String, _ detail: Swift.String) -> Swift.String {
                    #"{"name":"\#(name)","owner":"rule-codes","sha":"\#(Swift.String(repeating: "1", count: 40))","state":"\#(state)","part":"p","detail":"\#(detail)"}"#
                }

                @Test(.hang)
                func `a red result takes the reason of its log, and one without a log or without a reason stays`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let lines = [Self.result("a", "red", "exit 1"), Self.result("b", "red", "exit 1"), Self.result("c", "green", "")]
                    try stage.write(lines.joined(separator: "\n") + "\n", to: "out/results-1.jsonl")
                    let log = "Building\n/w/fleet/a/Sources/A/A.swift:4:1: error: cannot find 'x' in scope\n"
                    try stage.write(log, to: "kept/a.log")
                    try stage.write("Build complete!\n", to: "kept/c.log")
                    let before = try Fleet.Application.Sweep.lines("\(stage.root)/out/results-1.jsonl").map { try Sweep::Sweep.Result(json: $0) }
                    let ended = try await stage.run("sweep", "reason", "--logs", "kept", "out/")
                    let after = try Fleet.Application.Sweep.lines("\(stage.root)/out/results-1.jsonl").map { try Sweep::Sweep.Result(json: $0) }
                    let told = Fleet::Fleet.Sweep.Reason.result(before[0], log: log)
                    #expect(told.detail.contains("cannot find 'x' in scope"))
                    #expect(after == [told, before[1], before[2]])
                    #expect(ended.out == "reason a: \(told.detail.prefix(200))\n")
                }

                @Test(.hang)
                func `a line that is no result is an error that names its file`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("{}\n", to: "results.jsonl")
                    let ended = try await stage.run("sweep", "reason", "results.jsonl", exit: 2)
                    #expect(ended.err.hasPrefix("rule codes sweep reason: "))
                    #expect(ended.err.contains("a line of results.jsonl is no result: "))
                    #expect(try stage.text("results.jsonl") == "{}\n")
                }
            #endif
        }
    }
#endif
