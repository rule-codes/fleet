#if Command
    import JSON
    import Fleet
    import Fleet_Sweep
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Fixture {
        @Suite struct Test {
            @Test
            func `the work of the fixture names one package in one part and one shard`() throws {
                let work = Fleet.Application.Sweep.Fixture.work(shas: [("must-fail", "1234")])
                #expect(work.map(\.name) == ["heads.json", "graph.json", "plan.json", "checks.json", "lint.json", "hidden.json"])
                #expect(Swift.String(work[0].json[0]["sha"]) == "1234")
                #expect(Swift.String(work[2].json["parts"][0]["id"]) == "fixture")
                #expect(work[3].json["shards"][0].array?.map { Swift.String($0) } == ["must-fail"])
            }

            #if !os(Windows)
                static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(["sweep", "fixture", "--check"] + options, exit: code, environment: stage.redirected)
                }

                @Test(
                    .timeLimit(.minutes(5)),
                    arguments: [
                        ("linux", "fleet", "", 1), ("ios", "fleet", "", 1), ("lint", "lintfleet", "", 2), ("hidden", "checkfleet", "pinned", 1),
                        ("allocations", "checkfleet", "pinned", 1), ("reports", "reportfleet", "reportpinned", 2),
                    ]
                )
                func `the package of a check is a checkout in the folder that check reads, and a copy where one is compared`(
                    check: Swift.String,
                    fleet: Swift.String,
                    pinned: Swift.String,
                    commits: Swift.Int
                ) async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("stale", to: "fixture/\(fleet)/must-fail/stale")
                    let ended = try await Self.run(stage, check)
                    #expect(try !stage.exists("fixture/\(fleet)/must-fail/stale"))
                    let head = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/fixture/\(fleet)/must-fail", "rev-list", "HEAD"])
                    let shas = head.out.split(separator: "\n").map(Swift.String.init)
                    #expect(shas.count == commits)
                    #expect(ended.out.hasPrefix("fixture: must-fail at \(shas.first ?? "-")"))
                    #expect(ended.out.hasSuffix(" for the check \(check)\n"))
                    #expect(ended.out.contains(", must-not-build at ") == (check == "reports"))
                    #expect(try Fleet.Application.Sweep.heads("\(stage.root)/fixture/heads.json")["must-fail"]?.sha == shas.first)
                    for file in Fleet::Fleet.Sweep.Fixture(check: check).files(broken: true) {
                        #expect(try stage.text("fixture/\(fleet)/must-fail/\(file.path)") == file.text)
                    }
                    for folder in ["pinned", "reportpinned"] { #expect(try stage.exists("fixture/\(folder)/must-fail/Package.swift") == (folder == pinned)) }
                    #expect(try stage.exists("fixture/inventory.json") == (check == "allocations"))
                }

                @Test(.timeLimit(.minutes(5)))
                func `the package that passes takes the place of the one that fails`() async throws {
                    let stage = try Fleet.Application.Stage()
                    _ = try await Self.run(stage, "reports", "--into", "x")
                    _ = try await Self.run(stage, "reports", "--into", "x", "--passing")
                    let kind = Fleet::Fleet.Sweep.Fixture.reports
                    for (name, files) in [("must-fail", kind.files(broken: false)), ("must-not-build", kind.unbuildable(broken: false))] {
                        for file in files { #expect(try stage.text("x/reportpinned/\(name)/\(file.path)") == file.text) }
                    }
                }

                @Test(.timeLimit(.minutes(5)))
                func `no check, and a git that cannot write or copy, end with the status 2`() async throws {
                    let stage = try Fleet.Application.Stage()
                    #expect(try await stage.run("sweep", "fixture", exit: 2).err == "rule codes sweep fixture: --check names no check\n")
                    try stage.tool("git", "case \"$*\" in clone*) echo full >&2; exit 1;; esac")
                    #expect(try await Self.run(stage, "hidden", exit: 2).err == "rule codes sweep fixture: git could not copy must-fail: full\n\n")
                    try stage.tool("git", "echo full >&2; exit 1")
                    #expect(try await Self.run(stage, "hidden", exit: 2).err == "rule codes sweep fixture: git could not write fixture/checkfleet/must-fail: full\n\n")
                }

                @Test
                func `the inventory of the check that validates holds the package as an executable's`() {
                    #expect(Fleet.Application.Sweep.Fixture.inventory.serialize() == #"{"placement":[{"repository":"rule-codes/must-fail","readme":"E"}]}"#)
                }
            #endif
        }
    }
#endif
