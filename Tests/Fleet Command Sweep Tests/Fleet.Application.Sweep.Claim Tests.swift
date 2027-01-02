#if Command
    import Fleet_Command_Test_Support
    import Environment
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Synchronization
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Claim {
        @Suite(.instance) struct Test {
            @Test
            func `a time is read from ISO 8601 and from an HTTP Date header, and written back`() {
                #expect(Fleet.Application.Sweep.Claim.seconds("1970-01-01T00:00:00Z") == 0)
                #expect(Fleet.Application.Sweep.Claim.seconds("2026-12-20T08:34:00Z\n") == 1_797_755_640)
                #expect(Fleet.Application.Sweep.Claim.seconds("no time") == nil)
                #expect(Fleet.Application.Sweep.Claim.date(headers: "HTTP/2.0 200 OK\nDate: Sun, 20 Dec 2026 08:34:00 GMT\nEtag: x") == 1_797_755_640)
                #expect(Fleet.Application.Sweep.Claim.date(headers: "HTTP/2.0 200 OK") == nil)
                #expect(Fleet.Application.Sweep.Claim.text(1_797_755_640) == "2026-12-20T08:34:00Z")
            }

            @Test
            func `a whole sweep waits only for another platform's sweep that still goes`() {
                let going: [(platform: Swift.String, at: Swift.String)] = [("linux", "2026-12-20T08:00:00Z")]
                #expect(Fleet.Application.Sweep.Claim.waits(for: "linux", kind: "linux", going: going) == nil)
                #expect(Fleet.Application.Sweep.Claim.waits(for: "android", kind: "linux", going: going)?.contains("The whole linux sweep") == true)
                #expect(Fleet.Application.Sweep.Claim.waits(for: "android", kind: "linux", going: []) == nil)
            }

            @Test
            func `a claim names its time and its run, and one without a run is none`() {
                let claimant = Fleet.Application.Sweep.Claim.claimant("2026-12-20T08:00:00Z 7\n")
                #expect(claimant?.at == "2026-12-20T08:00:00Z")
                #expect(claimant?.run == 7)
                for text in ["", "2026-12-20T08:00:00Z\n", "2026-12-20T08:00:00Z x", "a 1 2"] {
                    #expect(Fleet.Application.Sweep.Claim.claimant(text) == nil, "\(text)")
                }
            }

            @Test
            func `gh's answer splits into headers and body at the first blank line`() {
                let parts = Fleet.Application.Sweep.Claim.split("HTTP/2.0 404 Not Found\r\nDate: x\r\n\r\n{\"message\":\"Not Found\"}")
                #expect(parts.headers == "HTTP/2.0 404 Not Found\nDate: x")
                #expect(parts.body == "{\"message\":\"Not Found\"}")
            }

            @Test
            func `an answer without a blank line is all headers`() {
                let parts = Fleet.Application.Sweep.Claim.split("HTTP/2.0 200 OK\r\nDate: x")
                #expect(parts.headers == "HTTP/2.0 200 OK\nDate: x")
                #expect(parts.body.isEmpty)
            }

            @Test
            func `a time keeps its offset, and any count of seconds is written without a crash`() {
                #expect(Fleet.Application.Sweep.Claim.seconds("1970-01-02T01:02:03+01:00") == 86_400 + 123)
                #expect(Fleet.Application.Sweep.Claim.seconds("1969-12-31T23:59:59Z") == -1)
                #expect(Fleet.Application.Sweep.Claim.text(0) == "1970-01-01T00:00:00Z")
                _ = Fleet.Application.Sweep.Claim.text(.min)
                _ = Fleet.Application.Sweep.Claim.text(.max)
            }

            @Test
            func `each month of an HTTP date is read, and what is no such date is none`() {
                let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
                for (index, month) in months.enumerated() {
                    let number = index < 9 ? "0\(index + 1)" : "\(index + 1)"
                    let read = Fleet.Application.Sweep.Claim.date(headers: "date: Mon, 5 \(month) 2026 01:02:03 GMT")
                    #expect(read != nil)
                    #expect(read == Fleet.Application.Sweep.Claim.seconds("2026-\(number)-05T01:02:03Z"))
                }
                for date in [
                    "", "Mon, 5 Jan 2026 01:02:03", "Mon, 5 Jan 2026 01:02:03 GMT x", "Mon, x Jan 2026 01:02:03 GMT", "Mon, 5 Foo 2026 01:02:03 GMT",
                    "Mon, 5 Jan x 01:02:03 GMT", "Mon, 5 Jan 2026 01:02 GMT", "Mon, 32 Jan 2026 01:02:03 GMT", "Mon, -5 Jan 2026 01:02:03 GMT",
                    "Mon, 5 Jan 99999999999999999 01:02:03 GMT",
                ] {
                    #expect(Fleet.Application.Sweep.Claim.date(headers: "Date: \(date)") == nil, "\(date)")
                }
            }

            #if !os(Windows)
                static let github = """
                    case "$*" in
                      *" -X PUT "*) exit "$(cat "$ANSWERS/put")";;
                      *"api -i "*) cat "$ANSWERS/listing"; exit "$(cat "$ANSWERS/code")";;
                      *starts/linux/broken*) exit 1;;
                      *starts/linux/*) cat "$ANSWERS/start";;
                      *actions/runs/7) cat "$ANSWERS/run";;
                    esac
                    """

                private static func stage(
                    listing: Swift.String = "[]",
                    headers: Swift.String = "HTTP/2.0 200 OK\r\nDate: Sun, 20 Dec 2026 08:34:00 GMT",
                    code: Swift.Int = 0,
                    put: Swift.Int = 0,
                    status: Swift.String = "in_progress"
                ) throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("gh", Self.github)
                    try stage.write("\(headers)\r\n\r\n\(listing)", to: "answers/listing")
                    try stage.write("\(code)", to: "answers/code")
                    try stage.write("\(put)", to: "answers/put")
                    try stage.write("2026-12-20T08:00:00Z 7\n", to: "answers/start")
                    try stage.write(#"{"status": "\#(status)"}"#, to: "answers/run")
                    return stage
                }

                private static func run(_ stage: Fleet.Application.Stage, exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(
                        "sweep",
                        "claim",
                        "--kind",
                        "linux",
                        "--platform",
                        "wasm",
                        exit: code,
                        environment: ["ANSWERS": "\(stage.root)/answers", "GITHUB_REPOSITORY": "rule-codes/.github", "GITHUB_RUN_ID": "9"]
                    )
                }

                @Test(.hang)
                func `a claim is written with the time of GitHub's clock, over the platform's last one`() async throws {
                    let stage = try Self.stage(listing: #"[{"type": "dir", "name": "old"}, {"type": "file", "name": "broken"}, {"type": "file", "name": "wasm", "sha": "a1"}]"#)
                    let ended = try await Self.run(stage)
                    #expect(ended.out == "Claimed the whole wasm sweep's start on the linux runners at 2026-12-20T08:34:00Z.\n")
                    #expect(
                        try stage.calls == [
                            "gh api -i repos/rule-codes/.github/contents/starts/linux?ref=sweeps",
                            "gh api -H Accept: application/vnd.github.raw repos/rule-codes/.github/contents/starts/linux/broken?ref=sweeps",
                            "gh api -X PUT repos/rule-codes/.github/contents/starts/linux/wasm -f message=The whole wasm sweep starts on the linux runners "
                                + "-f content=MjAyNi0xMi0yMFQwODozNDowMFogOQo= -f branch=sweeps -f committer[name]=Ada Tester "
                                + "-f committer[email]=ada@acme.example -f sha=a1",
                        ]
                    )
                }

                @Test(.hang)
                func `a sweep waits for another platform's whole sweep that still goes, and claims nothing`() async throws {
                    let stage = try Self.stage(listing: #"[{"type": "file", "name": "android"}]"#)
                    let ended = try await Self.run(stage, exit: 1)
                    #expect(ended.out.hasPrefix("The whole android sweep started at 2026-12-20T08:00:00Z is still going on the same linux runners"))
                    #expect(try !stage.calls.contains { $0.contains("PUT") })
                }

                @Test(.hang)
                func `a second whole sweep may start once the first ended`() async throws {
                    let listing = #"[{"type": "file", "name": "android"}]"#
                    let going = try Self.stage(listing: listing)
                    #expect(try await Self.run(going, exit: 1).out.contains("is still going"))
                    try going.write(#"{"status": "completed"}"#, to: "answers/run")
                    #expect(try await Self.run(going).out.hasPrefix("Claimed the whole wasm sweep's start"))
                    #expect(try going.calls.contains("gh api repos/rule-codes/.github/actions/runs/7"))
                }

                @Test(.hang, arguments: ["", "{", #"{"message": "Not Found"}"#])
                func `a run that cannot be read never stops a sweep`(answer: Swift.String) async throws {
                    let stage = try Self.stage(listing: #"[{"type": "file", "name": "android"}]"#)
                    try stage.write(answer, to: "answers/run")
                    #expect(try await Self.run(stage).out.hasPrefix("Claimed the whole wasm sweep's start"))
                }

                @Test(.hang)
                func `a claim takes the branch and the author it is given`() async throws {
                    let stage = try Self.stage()
                    let ended = try await stage.run(
                        "sweep",
                        "claim",
                        "--kind",
                        "linux",
                        "--platform",
                        "wasm",
                        "--repository",
                        "a/b",
                        "--branch",
                        "claims",
                        "--name",
                        "A B",
                        "--email",
                        "a@example.com",
                        environment: ["ANSWERS": "\(stage.root)/answers"]
                    )
                    #expect(ended.out.hasPrefix("Claimed "))
                    #expect(try stage.calls.first == "gh api -i repos/a/b/contents/starts/linux?ref=claims")
                    #expect(try stage.calls.last?.hasSuffix(" -f branch=claims -f committer[name]=A B -f committer[email]=a@example.com") == true)
                }

                @Test(.hang)
                func `an answer that is no list of starts holds none`() async throws {
                    #expect(try await Self.run(try Self.stage(listing: "{}")).out.hasPrefix("Claimed the whole wasm sweep's start"))
                }

                @Test(.hang)
                func `a kind without a folder yet is claimed without an earlier commit`() async throws {
                    let stage = try Self.stage(listing: "{}", headers: "HTTP/2.0 404 Not Found\r\nDate: Sun, 20 Dec 2026 08:34:00 GMT", code: 1)
                    let ended = try await Self.run(stage)
                    #expect(ended.out.hasPrefix("Claimed the whole wasm sweep's start"))
                    #expect(try stage.calls.last?.contains("sha=") == false)
                }

                @Test(.hang)
                func `a branch that cannot be read never stops a sweep`() async throws {
                    let unread = "The branch sweeps could not be read; the whole sweep goes on without a claim.\n"
                    for stage in [
                        try Self.stage(headers: "HTTP/2.0 200 OK"), try Self.stage(listing: "["),
                        try Self.stage(headers: "HTTP/2.0 500 Error\r\nDate: Sun, 20 Dec 2026 08:34:00 GMT", code: 1),
                    ] {
                        #expect(try await Self.run(stage).out == unread)
                        #expect(try stage.calls.count == 1)
                    }
                }

                @Test(.hang)
                func `a write that another claim beat is tried five times, each after a longer wait, and then the sweep goes on`() async throws {
                    let stage = try Self.stage(put: 1)
                    let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = stage.root as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, ["ANSWERS": "\(root)/answers"])
                            let clock = Fleet.Application.Stage.Still()
                            let claim = Fleet.Application.Sweep.Claim(kind: "linux", platform: "wasm")
                            #expect(await claim.claim(in: "rule-codes/.github", clock: clock) == 0)
                            #expect(clock.slept.withLock { $0 } == [.seconds(2), .seconds(4), .seconds(6), .seconds(8), .seconds(10)])
                            #expect(await claim.claim(in: "rule-codes/.github", clock: Fleet.Application.Stage.Still(isCancelled: true)) == 0)
                            try Environment.write("PATH", to: "/none")
                            #expect(await Fleet.Application.Sweep.Claim.gh(["api"]).code != 0)
                            let long = await Fleet.Application.Sweep.Claim.gh([Swift.String(repeating: "a", count: 1 << 21)])
                            #expect(long.code == -1)
                            #expect(long.out.isEmpty)
                        }
                    }
                    let said = Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self)
                    #expect(said.contains("The claim could not be written; the whole sweep goes on without one.\n"))
                    #expect(try stage.calls.count { $0.contains(" -X PUT ") } == 10)
                }

                @Test(.hang)
                func `a caller learns whether the whole sweep may go`() async throws {
                    let free = try Self.stage()
                    let taken = try Self.stage(listing: #"[{"type": "file", "name": "android"}]"#)
                    for (stage, isFree) in [(free, true), (taken, false)] {
                        await #expect(processExitsWith: .success) { [root = stage.root as Swift.String, isFree = isFree as Swift.Bool] in
                            try await Fleet.Instance.$current.withValue(.tested) {
                                try Fleet.Application.Stage.enter(root, ["ANSWERS": "\(root)/answers"])
                                var claim = Fleet.Application.Sweep.Claim(kind: "linux", platform: "wasm", repository: "rule-codes/.github")
                                #expect(await claim.claimed() == isFree)
                            }
                        }
                    }
                }

                @Test(.hang)
                func `a claim without a kind, a platform or a repository is refused`() async throws {
                    let stage = try Self.stage()
                    for options in [["--platform", "wasm", "--repository", "a/b"], ["--kind", "linux", "--repository", "a/b"], ["--kind", "linux", "--platform", "wasm"]] {
                        let ended = try await stage.run(["sweep", "claim"] + options, exit: 2)
                        #expect(ended.err == "rule codes sweep claim: --kind, --platform and a repository are needed\n")
                    }
                    #expect(try stage.calls.isEmpty)
                }
            #endif
        }
    }
#endif
