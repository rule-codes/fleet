#if Command
    import Fleet_Command_Test_Support
    import Command
    import File_System
    import JSON
    import Fleet
    import Sweep
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Settle {
        @Suite(.instance, .hang) struct Test {
            @Test
            func `each option is taken under its name`() throws {
                let options = ["--work", "w", "--sweeps", "s", "--platform", "p", "--aside"]
                let command = try Command.parse(Fleet.Application.Sweep.Settle.self, from: options, initial: .init())
                #expect([command.work, command.sweeps, command.platform] == ["w", "s", "p"])
                #expect(command.aside)
            }

            @Test
            func `a red that turns green in the next run on the same content stays red, and an aside run is not kept`() throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-sweep-settle-tests", key: "", suffix: "")
                let work = "\(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-sweep-settle-"))"
                defer { Fleet.Application.Sweep.remove(work) }
                try Fleet.Application.Compose.make(work)
                let file = "\(work)/results-linux-1.jsonl"
                func write(_ state: Sweep::Sweep.State, _ attempt: Sweep::Sweep.Attempt) throws {
                    let result = Sweep::Sweep.Result(
                        name: "alpha",
                        owner: "stack",
                        state: state,
                        detail: "",
                        part: "linux-1",
                        tests: 1,
                        passed: 1,
                        measurement: .init(content: "c", beneath: [:], outside: [:], compiler: "s", machine: "m", check: "k"),
                        attempts: [attempt]
                    )
                    try Fleet.Application.Compose.write(result.json.serialize() + "\n", at: file)
                }
                let settle = Fleet.Application.Sweep.Settle(work: work, sweeps: "\(work)/sweeps", platform: "linux")
                let aside = Fleet.Application.Sweep.Settle(work: work, sweeps: "\(work)/sweeps", platform: "linux", aside: true)
                try write(.red, .init(kind: .failed, detail: "", tests: ["A/a()"]))
                #expect(try aside.settle() == nil)
                #expect(try Fleet.Application.Sweep.lines("\(work)/sweeps/attempts/linux.jsonl").isEmpty)
                #expect(try settle.settle() == nil)
                try write(.green, .init(kind: .passed, detail: ""))
                #expect(try settle.settle() == nil)
                let settled = try Sweep::Sweep.Result(json: Fleet.Application.Sweep.lines(file)[0])
                #expect(settled.state == .red)
                #expect(settled.unstable == ["A/a()"])
            }

            #if !os(Windows)
                typealias Stage = Fleet.Application.Stage

                @Test
                func `a machine that failed three times in a row is named for a repository the sweep holds, and an unstable test is shown`() async throws {
                    let stage = try Stage()
                    let failing = Swift.Array(repeating: Sweep::Sweep.Attempt(kind: .machine, detail: "x"), count: 3)
                    let first = [Sweep::Sweep.Attempt(kind: .failed, detail: "", tests: ["A/a()"]), .init(kind: .passed, detail: "")]
                    let results = [Stage.result(.notrun, measured: nil, attempts: failing), Stage.result(.green, of: "beta", attempts: first), Stage.result(.green, of: "gamma")]
                    try stage.write(results.map { try $0.json.serialize() + "\n" }.joined(), to: "work/results-1.jsonl")
                    let settle = ["sweep", "settle", "--platform", "linux"]
                    let shown = "unstable beta: A/a()\nfirst failures: 1, unstable tests: 1\nmachine="
                    #expect(try await stage.run(settle + ["--aside"]).out == shown + "the machine or the network failed 3 times in a row or more for rule-codes/alpha\n")
                    #expect(try !stage.exists("work/sweeps/attempts"))
                    try stage.write(results.map { try $0.json.serialize() + "\n" }.joined(), to: "work/results-1.jsonl")
                    try stage.write(#"[{"name":"beta","owner":"rule-codes","sha":"1"}]"#, to: "work/heads.json")
                    #expect(try await stage.run(settle).out == shown + "\n")
                    #expect(try stage.text("work/sweeps/attempts/.gitattributes") == "*.jsonl merge=union\n")
                    #expect(try Fleet.Application.Sweep.lines("\(stage.root)/work/sweeps/attempts/linux.jsonl").count == 3)
                    try stage.write(#"[{"name":"alpha","owner":"rule-codes","sha":"1"}]"#, to: "work/heads.json")
                    #expect(try await stage.run(settle).out.hasSuffix(" in a row or more for rule-codes/alpha\n"))
                }

                @Test
                func `a sweep without a platform and a line that is no result are refused`() async throws {
                    let stage = try Stage()
                    #expect(try await stage.run("sweep", "settle", exit: 2).err == "rule codes sweep settle: --platform names no platform\n")
                    try stage.write("{}\n", to: "work/results-1.jsonl")
                    #expect(try await stage.run("sweep", "settle", "--platform", "linux", exit: 2).err.hasPrefix("rule codes sweep settle: a line of work/results-1.jsonl is no result: "))
                }

                @Test
                func `a result measured off the list of a sweep is held before it is judged`() async throws {
                    let stage = try Stage()
                    try stage.write(#"[{"name":"other","sha":"\#(Swift.String(repeating: "a", count: 40))","role":"row"}]"#, to: "work/list.json")
                    try stage.write(Stage.result(.green).json.serialize() + "\n", to: "work/results-1.jsonl")
                    #expect(try await stage.run("sweep", "settle", "--platform", "linux").out.hasPrefix("alpha: not measured on the list: the list does not hold alpha\n"))
                    let held = try #require(try Fleet.Application.Sweep.lines("\(stage.root)/work/results-1.jsonl").first)
                    #expect(Swift.String(held["state"]) == "notrun")
                }
            #endif
        }
    }
#endif
