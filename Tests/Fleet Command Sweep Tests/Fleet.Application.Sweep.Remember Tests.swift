#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Command
    import Git
    import JSON
    import NIST_FIPS_180
    import Fleet
    import Fleet_Sweep
    import Sweep
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Remember {
        @Suite(.instance, .hang) struct Test {
            typealias Stage = Fleet.Application.Stage

            static func run(_ stage: Stage, _ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Stage.Ended {
                try await stage.run(["sweep", "remember", "--platform", "linux", "--started", "then"] + options, exit: code)
            }

            @Test
            func `each option is taken under its name`() throws {
                let options = ["--work", "w", "--sweeps", "s", "--platform", "p", "--run", "r", "--started", "t", "--full"]
                let command = try Command.parse(Fleet.Application.Sweep.Remember.self, from: options, initial: .init())
                #expect([command.work, command.sweeps, command.platform, command.run, command.started] == ["w", "s", "p", "r", "t"])
                #expect(command.full)
            }

            @Test
            func `a result is kept with its run, and one that differs on the same key is named and dropped`() async throws {
                let stage = try Stage()
                try stage.write(Stage.result(.green).json.serialize() + "\n", to: "work/results-1.jsonl")
                try stage.write("no result", to: "work/results-1.json")
                try stage.write("no result", to: "work/other-1.jsonl")
                #expect(try await Self.run(stage, "--run", "runs/1").out == "results/linux.json holds 1 repositories\ndifferences=\n")
                let kept = try Fleet::Fleet.Sweep.Stored(json: JSON.parse(stage.text("work/sweeps/results/linux.json")))
                #expect(kept.results["rule-codes/alpha"]?.first?.origin == .init(run: "runs/1", at: "then"))
                #expect(try !stage.exists("work/sweeps/full"))
                try stage.write(Stage.result(.red).json.serialize() + "\n", to: "work/results-1.jsonl")
                try stage.write(Stage.result(.green, of: "beta").json.serialize() + "\n", to: "work/results-2.jsonl")
                let differs =
                    "rule-codes/alpha is red in runs/2 and was green in runs/1 with the same measurement key: a test is unstable, or the key misses an input"
                #expect(try await Self.run(stage, "--run", "runs/2", "--full").out == "results/linux.json holds 1 repositories\ndifferences=\(differs)\n")
                #expect(try stage.text("work/sweeps/full/linux") == "then\n")
            }

            @Test
            func `the results of a list are kept for the next one, and each record of the run names the list`() async throws {
                let stage = try Stage()
                let list = try Sweep::Sweep.List(parsing: #"[{"name":"alpha","sha":"\#(Swift.String(repeating: "a", count: 40))","role":"row"}]"#)
                try stage.write(list.text, to: "work/list.json")
                let line = Sweep::Sweep.List.Kept.Line(key: "k", repository: .init(owner: "rule-codes", name: "alpha"), line: .object([("name", "alpha")]))
                try stage.write(line.json.serialize() + "\n", to: "work/keyed-linux--1.jsonl")
                try stage.write("{}", to: "work/sweeps/records/linux/now-7.json")
                let ended = try await Self.run(stage, "--run", "runs/7")
                #expect(ended.out == "listed/linux.jsonl keeps 1 results of this list\n1 records name the list \(list.digest.hex)\ndifferences=\n")
                #expect(try stage.text("work/sweeps/listed/.gitattributes") == "*.jsonl merge=union\n")
                #expect(try stage.text("work/sweeps/listed/linux.jsonl").contains(#""origin":{"run":"runs/7","at":"then"}"#))
                try stage.write("{}", to: "work/post/records/linux/now-7.json")
                _ = try await Self.run(stage, "--run", "runs/7")
                #expect(try stage.text("work/post/records/linux/now-7.json") == #"{"list":"\#(list.digest.hex)"}"# + "\n")
                #expect(try await Self.run(stage, "--run", "runs/8", exit: 2).err == "rule codes sweep remember: work/sweeps/records holds no record of runs/8\n")
            }

            @Test
            func `a file above the size the branch takes is refused with its name and size, and the file there stays`() throws {
                let stage = try Stage()
                try stage.write("old", to: "kept.jsonl")
                let file = "\(stage.root)/kept.jsonl"
                let error = #expect(throws: Fleet::Fleet.Error.self) { try Fleet.Application.Sweep.Remember.write("12345", at: file, most: 4) }
                #expect(error.map { "\($0)".contains("\(file) would be 5 bytes, more than the 4 it may be") } == true)
                #expect(try stage.text("kept.jsonl") == "old")
                try Fleet.Application.Sweep.Remember.write("1234", at: file, most: 4)
                #expect(try stage.text("kept.jsonl") == "1234")
                #expect(Fleet.Application.Sweep.Remember.most == 90_000_000)
            }

            @Test
            func `a run that is not named and a result that cannot be read are refused`() async throws {
                let stage = try Stage()
                #expect(try await Self.run(stage, exit: 2).err == "rule codes sweep remember: --platform and --run are needed\n")
                #expect(try await stage.run("sweep", "remember", "--run", "r", exit: 2).err == "rule codes sweep remember: --platform and --run are needed\n")
                try stage.write("{}\n", to: "work/results-1.jsonl")
                #expect(try await Self.run(stage, "--run", "r", exit: 2).err.hasPrefix("rule codes sweep remember: a result cannot be read: "))
            }
        }
    }
#endif
