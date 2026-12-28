#if Command
    import Environment
    import Rule
    import Synchronization
    import Testing

    @testable import Rule_Command

    extension Rule.Application.Sweep.Claim {
        @Suite struct Test {
            @Test
            func `a time is read from ISO 8601 and from an HTTP Date header, and written back`() {
                #expect(Rule.Application.Sweep.Claim.seconds("1970-01-01T00:00:00Z") == 0)
                #expect(Rule.Application.Sweep.Claim.seconds("2026-12-20T08:34:00Z\n") == 1_797_755_640)
                #expect(Rule.Application.Sweep.Claim.seconds("no time") == nil)
                #expect(Rule.Application.Sweep.Claim.date(headers: "HTTP/2.0 200 OK\nDate: Sun, 20 Dec 2026 08:34:00 GMT\nEtag: x") == 1_797_755_640)
                #expect(Rule.Application.Sweep.Claim.date(headers: "HTTP/2.0 200 OK") == nil)
                #expect(Rule.Application.Sweep.Claim.text(1_797_755_640) == "2026-12-20T08:34:00Z")
            }

            @Test
            func `a whole sweep waits only for another platform's start less than an hour ago`() {
                let now = 1_797_755_640
                let starts: [(platform: Swift.String, at: Swift.String)] = [
                    ("linux", "2026-12-20T08:00:00Z\n"),
                    ("android", "2026-12-20T07:00:00Z\n"),
                    ("wasm", "unreadable"),
                ]
                #expect(Rule.Application.Sweep.Claim.waits(for: "linux", kind: "linux", starts: starts, now: now) == nil)
                #expect(Rule.Application.Sweep.Claim.waits(for: "android", kind: "linux", starts: starts, now: now)?.contains("The whole linux sweep") == true)
                #expect(Rule.Application.Sweep.Claim.waits(for: "android", kind: "linux", starts: starts, now: now + 3_600) == nil)
            }

            @Test
            func `gh's answer splits into headers and body at the first blank line`() {
                let parts = Rule.Application.Sweep.Claim.split("HTTP/2.0 404 Not Found\r\nDate: x\r\n\r\n{\"message\":\"Not Found\"}")
                #expect(parts.headers == "HTTP/2.0 404 Not Found\nDate: x")
                #expect(parts.body == "{\"message\":\"Not Found\"}")
            }

            @Test
            func `an answer without a blank line is all headers`() {
                let parts = Rule.Application.Sweep.Claim.split("HTTP/2.0 200 OK\r\nDate: x")
                #expect(parts.headers == "HTTP/2.0 200 OK\nDate: x")
                #expect(parts.body.isEmpty)
            }

            @Test
            func `a time keeps its offset, and any count of seconds is written without a crash`() {
                #expect(Rule.Application.Sweep.Claim.seconds("1970-01-02T01:02:03+01:00") == 86_400 + 123)
                #expect(Rule.Application.Sweep.Claim.seconds("1969-12-31T23:59:59Z") == -1)
                #expect(Rule.Application.Sweep.Claim.text(0) == "1970-01-01T00:00:00Z")
                _ = Rule.Application.Sweep.Claim.text(.min)
                _ = Rule.Application.Sweep.Claim.text(.max)
            }

            @Test
            func `a start is an hour old at the second, at any time`() {
                let starts: [(platform: Swift.String, at: Swift.String)] = [("linux", "1970-01-01T00:00:00Z")]
                func waits(at now: Swift.Int) -> Swift.Bool { Rule.Application.Sweep.Claim.waits(for: "wasm", kind: "linux", starts: starts, now: now) != nil }
                #expect(waits(at: 3_599))
                #expect(!waits(at: 3_600))
                #expect(!waits(at: .max))
                #expect(waits(at: .min))
                let before: [(platform: Swift.String, at: Swift.String)] = [("linux", "1960-01-01T00:00:00Z")]
                #expect(Rule.Application.Sweep.Claim.waits(for: "wasm", kind: "linux", starts: before, now: .max) == nil)
            }

            @Test
            func `each month of an HTTP date is read, and what is no such date is none`() {
                let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
                for (index, month) in months.enumerated() {
                    let number = index < 9 ? "0\(index + 1)" : "\(index + 1)"
                    let read = Rule.Application.Sweep.Claim.date(headers: "date: Mon, 5 \(month) 2026 01:02:03 GMT")
                    #expect(read != nil)
                    #expect(read == Rule.Application.Sweep.Claim.seconds("2026-\(number)-05T01:02:03Z"))
                }
                for date in [
                    "", "Mon, 5 Jan 2026 01:02:03", "Mon, 5 Jan 2026 01:02:03 GMT x", "Mon, x Jan 2026 01:02:03 GMT", "Mon, 5 Foo 2026 01:02:03 GMT",
                    "Mon, 5 Jan x 01:02:03 GMT", "Mon, 5 Jan 2026 01:02 GMT", "Mon, 32 Jan 2026 01:02:03 GMT", "Mon, -5 Jan 2026 01:02:03 GMT",
                    "Mon, 5 Jan 99999999999999999 01:02:03 GMT",
                ] {
                    #expect(Rule.Application.Sweep.Claim.date(headers: "Date: \(date)") == nil, "\(date)")
                }
            }

            #if !os(Windows)
                static let github = """
                    case "$*" in
                      *" -X PUT "*) exit "$(cat "$ANSWERS/put")";;
                      *"api -i "*) cat "$ANSWERS/listing"; exit "$(cat "$ANSWERS/code")";;
                      *starts/linux/broken*) exit 1;;
                      *starts/linux/*) cat "$ANSWERS/start";;
                    esac
                    """

                private static func stage(
                    listing: Swift.String = "[]",
                    headers: Swift.String = "HTTP/2.0 200 OK\r\nDate: Sun, 20 Dec 2026 08:34:00 GMT",
                    code: Swift.Int = 0,
                    put: Swift.Int = 0
                ) throws -> Rule.Application.Stage {
                    let stage = try Rule.Application.Stage()
                    try stage.tool("gh", Self.github)
                    try stage.write("\(headers)\r\n\r\n\(listing)", to: "answers/listing")
                    try stage.write("\(code)", to: "answers/code")
                    try stage.write("\(put)", to: "answers/put")
                    try stage.write("2026-12-20T08:00:00Z\n", to: "answers/start")
                    return stage
                }

                private static func run(_ stage: Rule.Application.Stage, exit code: Swift.Int32 = 0) async throws -> Rule.Application.Stage.Ended {
                    try await stage.run(
                        "sweep",
                        "claim",
                        "--kind",
                        "linux",
                        "--platform",
                        "wasm",
                        exit: code,
                        environment: ["ANSWERS": "\(stage.root)/answers", "GITHUB_REPOSITORY": "rule-codes/.github"]
                    )
                }

                @Test(.timeLimit(.minutes(1)))
                func `a claim is written with the time of GitHub's clock, over the platform's last one`() async throws {
                    let stage = try Self.stage(listing: #"[{"type": "dir", "name": "old"}, {"type": "file", "name": "broken"}, {"type": "file", "name": "wasm", "sha": "a1"}]"#)
                    let ended = try await Self.run(stage)
                    #expect(ended.out == "Claimed the whole wasm sweep's start on the linux runners at 2026-12-20T08:34:00Z.\n")
                    #expect(
                        try stage.calls == [
                            "gh api -i repos/rule-codes/.github/contents/starts/linux?ref=sweeps",
                            "gh api -H Accept: application/vnd.github.raw repos/rule-codes/.github/contents/starts/linux/broken?ref=sweeps",
                            "gh api -X PUT repos/rule-codes/.github/contents/starts/linux/wasm -f message=The whole wasm sweep starts on the linux runners "
                                + "-f content=MjAyNi0xMi0yMFQwODozNDowMFoK -f branch=sweeps -f committer[name]=Coen ten Thije Boonkkamp "
                                + "-f committer[email]=coen@coenttb.com -f sha=a1",
                        ]
                    )
                }

                @Test(.timeLimit(.minutes(1)))
                func `a sweep waits for another platform's start less than an hour ago, and claims nothing`() async throws {
                    let stage = try Self.stage(listing: #"[{"type": "file", "name": "android"}]"#)
                    let ended = try await Self.run(stage, exit: 1)
                    #expect(ended.out.hasPrefix("The whole android sweep started at 2026-12-20T08:00:00Z\n, less than an hour ago, on the same linux runners"))
                    #expect(try !stage.calls.contains { $0.contains("PUT") })
                }

                @Test(.timeLimit(.minutes(1)))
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

                @Test(.timeLimit(.minutes(1)))
                func `an answer that is no list of starts holds none`() async throws {
                    #expect(try await Self.run(try Self.stage(listing: "{}")).out.hasPrefix("Claimed the whole wasm sweep's start"))
                }

                @Test(.timeLimit(.minutes(1)))
                func `a kind without a folder yet is claimed without an earlier commit`() async throws {
                    let stage = try Self.stage(listing: "{}", headers: "HTTP/2.0 404 Not Found\r\nDate: Sun, 20 Dec 2026 08:34:00 GMT", code: 1)
                    let ended = try await Self.run(stage)
                    #expect(ended.out.hasPrefix("Claimed the whole wasm sweep's start"))
                    #expect(try stage.calls.last?.contains("sha=") == false)
                }

                @Test(.timeLimit(.minutes(1)))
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

                @Test(.timeLimit(.minutes(1)))
                func `a write that another claim beat is tried five times, each after a longer wait, and then the sweep goes on`() async throws {
                    let stage = try Self.stage(put: 1)
                    let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = stage.root as Swift.String] in
                        try Rule.Application.Stage.enter(root, ["ANSWERS": "\(root)/answers"])
                        let clock = Rule.Application.Stage.Still()
                        let claim = Rule.Application.Sweep.Claim(kind: "linux", platform: "wasm")
                        #expect(await claim.claim(in: "rule-codes/.github", clock: clock) == 0)
                        #expect(clock.slept.withLock { $0 } == [.seconds(2), .seconds(4), .seconds(6), .seconds(8), .seconds(10)])
                        #expect(await claim.claim(in: "rule-codes/.github", clock: Rule.Application.Stage.Still(isCancelled: true)) == 0)
                        try Environment.write("PATH", to: "/none")
                        #expect(await Rule.Application.Sweep.Claim.gh(["api"]).code != 0)
                        let long = await Rule.Application.Sweep.Claim.gh([Swift.String(repeating: "a", count: 1 << 18)])
                        #expect(long.code == -1)
                        #expect(long.out.isEmpty)
                    }
                    let said = Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self)
                    #expect(said.contains("The claim could not be written; the whole sweep goes on without one.\n"))
                    #expect(try stage.calls.count { $0.contains(" -X PUT ") } == 10)
                }

                @Test(.timeLimit(.minutes(1)))
                func `a caller learns whether the whole sweep may go`() async throws {
                    let free = try Self.stage()
                    let taken = try Self.stage(listing: #"[{"type": "file", "name": "android"}]"#)
                    for (stage, isFree) in [(free, true), (taken, false)] {
                        await #expect(processExitsWith: .success) { [root = stage.root as Swift.String, isFree = isFree as Swift.Bool] in
                            try Rule.Application.Stage.enter(root, ["ANSWERS": "\(root)/answers"])
                            var claim = Rule.Application.Sweep.Claim(kind: "linux", platform: "wasm", repository: "rule-codes/.github")
                            #expect(await claim.claimed() == isFree)
                        }
                    }
                }

                @Test(.timeLimit(.minutes(1)))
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
