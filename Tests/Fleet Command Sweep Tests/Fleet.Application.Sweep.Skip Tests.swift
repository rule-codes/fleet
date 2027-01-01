#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Fleet_Policy
    import Fleet_Policy_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Skip {
        @Suite(.tested) struct Test {
            static let now = 1_797_755_640

            @Test
            func `a sweep with no head moved and no lint owed is skipped, unless forced`() {
                let idle = Fleet.Application.Sweep.Skip()
                let decision = idle.decide(owed: 0, moved: false, record: "r", started: nil, lastWhole: nil, now: Self.now, claimed: true)
                #expect(decision.skip)
                #expect(!decision.whole)
                #expect(decision.lines == ["No head moved since the last sweep (r)."])
                let forced = Fleet.Application.Sweep.Skip(force: true)
                #expect(!forced.decide(owed: 0, moved: false, record: "r", started: nil, lastWhole: nil, now: Self.now, claimed: true).skip)
                #expect(!idle.decide(owed: 1, moved: false, record: "r", started: nil, lastWhole: nil, now: Self.now, claimed: true).skip)
            }

            @Test
            func `the first census sweep after the night's hour is whole, and waits when its claim is refused`() throws {
                let skip = Fleet.Application.Sweep.Skip(census: true, night: 2, window: 20, every: 6)
                #expect(Fleet.Application.Sweep.Claim.text(try #require(skip.night(now: Self.now))) == "2026-12-20T02:00:00Z")
                let before = (text: "2026-12-19T23:00:00Z", seconds: Fleet.Application.Sweep.Claim.seconds("2026-12-19T23:00:00Z"))
                let whole = skip.decide(owed: 0, moved: true, record: "r", started: Self.now - 60, lastWhole: before, now: Self.now, claimed: true)
                #expect(whole.whole)
                #expect(!whole.skip)
                let waits = skip.decide(owed: 0, moved: true, record: "r", started: nil, lastWhole: nil, now: Self.now, claimed: false)
                #expect(!waits.whole)
                #expect(waits.skip)
            }

            @Test
            func `everything is measured in full when it never was, and again a week later`() {
                #expect(Fleet.Application.Sweep.Skip.owesFull(last: nil, now: Self.now))
                #expect(!Fleet.Application.Sweep.Skip.owesFull(last: Self.now - 6 * 86_400, now: Self.now))
                #expect(Fleet.Application.Sweep.Skip.owesFull(last: Self.now - 7 * 86_400 + 3_600, now: Self.now))
            }

            @Test
            func `a narrow census sweep keeps to its window and its interval`() {
                let after = (text: "2026-12-20T03:00:00Z", seconds: Fleet.Application.Sweep.Claim.seconds("2026-12-20T03:00:00Z"))
                let outside = Fleet.Application.Sweep.Skip(census: true, night: 2, window: 20)
                let late = outside.decide(owed: 0, moved: true, record: "r", started: nil, lastWhole: after, now: Self.now, claimed: true)
                #expect(late.skip)
                #expect(late.lines == ["It is 8:00 UTC; this sweep starts from 20:00 to three hours later."])
                let inside = Fleet.Application.Sweep.Skip(census: true, night: 2, window: 7, every: 6)
                #expect(inside.decide(owed: 0, moved: true, record: "r", started: Self.now - 3_600, lastWhole: after, now: Self.now, claimed: true).skip)
                #expect(!inside.decide(owed: 0, moved: true, record: "r", started: Self.now - 7 * 3_600, lastWhole: after, now: Self.now, claimed: true).skip)
            }

            #if !os(Windows)
                static let github = """
                    case "$*" in
                      *state/linux.json*) cat ../answers/state;;
                      *whole/linux*) printf 'HTTP/2.0 200 OK\\r\\nDate: Sun, 20 Dec 2026 08:34:00 GMT\\r\\n\\r\\n'; cat ../answers/whole;;
                      *full/linux*) cat ../answers/full;;
                      *records/linux/7.json*) cat ../answers/record;;
                      *" -X PUT "*) exit 0;;
                      *starts/linux*) printf 'HTTP/2.0 200 OK\\r\\nDate: Sun, 20 Dec 2026 08:34:00 GMT\\r\\n\\r\\n[]';;
                      *) exit 1;;
                    esac
                    """

                static let git = """
                    case "$*" in
                      clone*) for last; do :; done; mkdir -p "$last";;
                      *ls-tree*) cat ../answers/tree;;
                    esac
                    """

                private static func stage() throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("gh", Self.github)
                    try stage.tool("git", Self.git)
                    try stage.write(#"[{"name": "json", "sha": "a1"}, {"name": "text", "sha": "b2"}]"#, to: "here/work/heads.json")
                    try stage.write(#"{"heads": {"json": "a1", "text": "b2"}, "record": "records/linux/7.json", "started": "2026-12-20T07:00:00Z"}"#, to: "answers/state")
                    try stage.write("2026-12-19T03:00:00Z\n", to: "answers/whole")
                    try stage.write("2026-12-10T03:00:00Z\n", to: "answers/full")
                    try stage.write(#"{"results": [{"name": "text", "state": "notrun", "detail": "the time ran out"}]}"#, to: "answers/record")
                    try stage.write("100644 blob 1111111111111111111111111111111111111111\tPackage.swift\n", to: "answers/tree")
                    return stage
                }

                private static func run(
                    _ stage: Fleet.Application.Stage,
                    _ options: Swift.String...,
                    exit code: Swift.Int32 = 0
                ) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(["sweep", "skip", "--platform", "linux", "--kind", "linux", "--repository", "rule-codes/.github"] + options, exit: code, in: "here")
                }

                @Test(.hang)
                func `the night's whole sweep is claimed, and is full when the last full one is a week old`() async throws {
                    let stage = try Self.stage()
                    let ended = try await Self.run(stage, "--census", "--night", "2", "--force")
                    #expect(ended.out.contains("moved=false owed=0\n"))
                    #expect(ended.out.contains("Whole: the last whole sweep started at 2026-12-19T03:00:00Z, before the night of 2026-12-20T02:00:00Z.\n"))
                    #expect(ended.out.contains("Full: a week has passed"))
                    #expect(ended.out.hasSuffix("whole=true\nfull=true\nskip=false\n"))
                    try stage.write("2026-12-19T03:00:00Z\n", to: "answers/full")
                    let recent = try await Self.run(stage, "--census", "--night", "2", "--force")
                    #expect(recent.out.hasSuffix("whole=true\nfull=false\nskip=false\n"))
                    #expect(try stage.calls.contains { $0.contains("-X PUT repos/rule-codes/.github/contents/starts/linux/linux") })
                }

                @Test(.hang)
                func `a sweep for which no head moved is skipped, and claims nothing`() async throws {
                    let stage = try Self.stage()
                    let ended = try await Self.run(stage, "--census", "--night", "2")
                    #expect(ended.out.contains("No head moved since the last sweep (records/linux/7.json).\n"))
                    #expect(ended.out.hasSuffix("whole=false\nfull=false\nskip=true\n"))
                    #expect(try !stage.calls.contains { $0.contains("starts/") })
                }

                @Test(.hang, arguments: [["--relint"], ["--only", "json"]])
                func `a sweep that is asked for runs although no head moved`(options: [Swift.String]) async throws {
                    let stage = try Self.stage()
                    let ended = try await stage.run(["sweep", "skip", "--platform", "linux", "--repository", "rule-codes/.github"] + options, in: "here")
                    #expect(ended.out.hasSuffix("skip=false\n"))
                }

                @Test(.hang)
                func `the hours between sweeps and the work directory are the options'`() async throws {
                    let stage = try Self.stage()
                    try stage.write(#"[{"name": "json", "sha": "a2"}]"#, to: "here/other/heads.json")
                    let ended = try await Self.run(stage, "--census", "--every", "2", "--work", "other")
                    #expect(ended.out.contains("moved=true "))
                    #expect(ended.out.contains("The last sweep started at 2026-12-20T07:00:00Z, less than 2 hours ago.\n"))
                    #expect(ended.out.hasSuffix("skip=true\n"))
                    #expect(try stage.exists("here/other/last.json"))
                }

                @Test(.hang)
                func `a lint owed keeps the sweep, and what the last one had no time for is written down`() async throws {
                    let stage = try Self.stage()
                    let ended = try await Self.run(stage, "--lint")
                    #expect(ended.out.contains("moved=false owed=2\n"))
                    #expect(ended.out.contains("owed=1 to test first: "))
                    #expect(ended.out.hasSuffix("whole=false\nfull=false\nskip=false\n"))
                    #expect(try stage.text("here/work/owed.txt") == "text\n")
                    let id = try stage.text("here/work/lintid")
                    #expect(
                        id == Fleet::Fleet.Sweep.Lint.Identity.id(listing: try stage.text("answers/tree"), revisions: Fleet.Application.Version.revisions, rules: Fleet::Fleet.Policy.current.rules)
                            + "\n"
                    )
                    #expect(ended.out.contains("rule's lint rules have the id \(id)"))
                    #expect(try stage.calls.count { $0.hasPrefix("git clone ") } == 1)
                    _ = try await Self.run(stage, "--lint")
                    #expect(try stage.calls.count { $0.hasPrefix("git clone ") } == 1)
                }

                @Test(.hang)
                func `a sweep without any earlier state runs, owes nothing first, and its record that cannot be read is named`() async throws {
                    let stage = try Self.stage()
                    try stage.write("{", to: "answers/record")
                    try stage.write("{", to: "answers/state")
                    let stateless = try await Self.run(stage)
                    #expect(stateless.out.contains("moved=true "))
                    try stage.write(#"{"record": "records/linux/7.json"}"#, to: "answers/state")
                    let torn = try await Self.run(stage)
                    #expect(torn.err.contains("records/linux/7.json of rule-codes/.github cannot be read; nothing is owed first: "))
                    try stage.tool(
                        "gh",
                        Self.github.replacing("cat ../answers/state", with: "exit 1").replacing("cat ../answers/whole", with: "exit 1").replacing("cat ../answers/full", with: "exit 1")
                    )
                    let ended = try await Self.run(stage, "--census", "--night", "2")
                    #expect(ended.out.contains("moved=true owed=0\n"))
                    #expect(ended.out.contains("Whole: the last whole sweep started at no known time, "))
                    #expect(ended.out.hasSuffix("whole=true\nfull=true\nskip=false\n"))
                    #expect(try stage.text("here/work/owed.txt") == "\n")
                }

                @Test(.hang)
                func `a sweep that no platform names, or whose clock, clone or tree cannot be read, stops`() async throws {
                    let stage = try Self.stage()
                    let nameless = try await stage.run("sweep", "skip", exit: 2, in: "here")
                    #expect(nameless.err.contains("rule codes sweep skip: "))
                    #expect(nameless.err.contains("--platform names no platform"))
                    let hourless = try await Self.run(stage, "--night", "24", exit: 2)
                    #expect(hourless.err.contains("--night 24 is no hour from 0 to 23, and not -1 for none"))
                    let windowless = try await Self.run(stage, "--window=-2", exit: 2)
                    #expect(windowless.err.contains("--window -2 is no hour from 0 to 23, and not -1 for none"))
                    try stage.tool("gh", "exit 1")
                    let timeless = try await stage.run("sweep", "skip", "--platform", "linux", exit: 2, in: "here", environment: ["GITHUB_REPOSITORY": "rule-codes/sweeps"])
                    #expect(timeless.err.contains("GitHub's clock could not be read from repos/rule-codes/sweeps"))
                    let unnamed = try await stage.run("sweep", "skip", "--platform", "linux", exit: 2, in: "here")
                    #expect(unnamed.err.contains("GitHub's clock could not be read from repos/rule-codes/.github"))
                    try stage.tool("git", "echo 'fatal: no tree' >&2; exit 128")
                    let treeless = try await Self.run(stage, exit: 2)
                    #expect(treeless.err.contains("rule's tree could not be read: fatal: no tree"))
                    Fleet.Application.Sweep.remove("\(stage.root)/here/work/rule.git")
                    let uncloned = try await Self.run(stage, exit: 2)
                    #expect(uncloned.err.contains("rule could not be cloned: fatal: no tree"))
                }
            #endif

            @Test
            func `a whole sweep is owed once a night, by census alone, and never for a named repository`() throws {
                let skip = Fleet.Application.Sweep.Skip(census: true, night: 2)
                let night = try #require(skip.night(now: Self.now))
                #expect(skip.owesWhole(skip: false, lastWhole: night - 1, now: Self.now))
                #expect(!skip.owesWhole(skip: false, lastWhole: night, now: Self.now))
                #expect(!skip.owesWhole(skip: true, lastWhole: nil, now: Self.now))
                #expect(!Fleet.Application.Sweep.Skip(night: 2).owesWhole(skip: false, lastWhole: nil, now: Self.now))
                #expect(!Fleet.Application.Sweep.Skip(census: true).owesWhole(skip: false, lastWhole: nil, now: Self.now))
                #expect(Fleet.Application.Sweep.Skip(census: true, night: 0).owesWhole(skip: false, lastWhole: nil, now: Self.now))
                #expect(!Fleet.Application.Sweep.Skip(only: ["json"], census: true, night: 2).owesWhole(skip: false, lastWhole: nil, now: Self.now))
            }

            @Test
            func `the night's hour starts at that second, and before it the night is yesterday's`() {
                let skip = Fleet.Application.Sweep.Skip(night: 2)
                #expect(skip.night(now: 2 * 3_600) == 2 * 3_600)
                #expect(skip.night(now: 2 * 3_600 - 1) == 2 * 3_600 - 86_400)
                #expect(skip.night(now: 0) == 2 * 3_600 - 86_400)
                #expect(skip.night(now: -1) == nil)
                for night in [-1, 24, Swift.Int.max] { #expect(Fleet.Application.Sweep.Skip(night: night).night(now: Self.now) == nil) }
                for now in stride(from: 0, to: 3 * 86_400, by: 1_799) {
                    for night in 0..<24 {
                        let start = now - now % 86_400 + night * 3_600
                        #expect(Fleet.Application.Sweep.Skip(night: night).night(now: now) == (start > now ? start - 86_400 : start))
                    }
                }
            }

            @Test
            func `a sweep is idle only when nothing asks for it`() {
                #expect(Fleet.Application.Sweep.Skip().idle(owed: 0, moved: false))
                #expect(Fleet.Application.Sweep.Skip(only: [""]).idle(owed: 0, moved: false))
                #expect(!Fleet.Application.Sweep.Skip().idle(owed: 0, moved: true))
                #expect(!Fleet.Application.Sweep.Skip(relint: true).idle(owed: 0, moved: false))
                #expect(!Fleet.Application.Sweep.Skip(only: ["json"]).idle(owed: 0, moved: false))
            }

            @Test
            func `the window is three hours long, from its first hour on, also across midnight`() {
                func skipped(_ window: Swift.Int, at hour: Swift.Int, census: Swift.Bool = true) -> Swift.Bool {
                    Fleet.Application.Sweep.Skip(census: census, window: window)
                        .decide(owed: 0, moved: true, record: "r", started: nil, lastWhole: nil, now: hour * 3_600, claimed: true).skip
                }
                #expect((0..<24).filter { !skipped(20, at: $0) } == [20, 21, 22])
                #expect((0..<24).filter { !skipped(23, at: $0) } == [0, 1, 23])
                #expect((0..<24).filter { !skipped(0, at: $0) } == [0, 1, 2])
                #expect((0..<24).allSatisfy { !skipped(-1, at: $0) && !skipped(5, at: $0, census: false) })
            }

            @Test
            func `an interval counts from the last start, to the second`() {
                func decision(every: Swift.Int, since started: Swift.Int?, census: Swift.Bool = true) -> Decision {
                    Fleet.Application.Sweep.Skip(census: census, every: every)
                        .decide(owed: 0, moved: true, record: "r", started: started, lastWhole: nil, now: Self.now, claimed: true)
                }
                let early = decision(every: 6, since: Self.now - 6 * 3_600 + 1)
                #expect(early.skip)
                #expect(early.lines == ["The last sweep started at 2026-12-20T02:34:01Z, less than 6 hours ago."])
                #expect(!decision(every: 6, since: Self.now - 6 * 3_600).skip)
                #expect(!decision(every: 6, since: nil).skip)
                #expect(!decision(every: 0, since: Self.now + 1).skip)
                #expect(!decision(every: 6, since: Self.now, census: false).skip)
                #expect(decision(every: 6, since: Self.now + 1).skip)
                #expect(decision(every: .max, since: 0).skip)
                #expect(Fleet.Application.Sweep.Skip.text(.max) == "\(Swift.Int.max) seconds after 1970")
            }

            @Test
            func `everything is measured in full from the 156th hour on`() {
                #expect(!Fleet.Application.Sweep.Skip.owesFull(last: Self.now - 156 * 3_600 + 1, now: Self.now))
                #expect(Fleet.Application.Sweep.Skip.owesFull(last: Self.now - 156 * 3_600, now: Self.now))
            }
        }
    }
#endif

#if Command && !os(Windows)
    extension Fleet.Application.Sweep.Skip.Test {
        @Test(.hang) func `where rule's engine is a package of its own the clone of rule takes its blobs`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.tool("git", Fleet.Application.Stage.engine)
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                try await Fleet.Policy.$current.withValue(.acme(identity: .init(engine: "leaf"))) {
                    try Fleet.Application.Stage.enter(root)
                    _ = try await Fleet.Application.Sweep.Skip.identity(work: "\(root)/work")
                }
            }
            #expect(try stage.calls.contains("git clone -q --bare --single-branch --depth 1 https://github.com/acme/tool \(stage.root)/work/rule.git"))
        }
    }
#endif
