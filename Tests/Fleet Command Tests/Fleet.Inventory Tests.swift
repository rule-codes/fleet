#if Command
    import Fleet_Command_Test_Support
    import Process_Current
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Synchronization
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Inventory {
        @Suite(.instance) struct Test {
            typealias Answer = (text: Swift.String?, said: Swift.String, again: Swift.Bool)

            static let unavailable = "curl: (22) The requested URL returned error: 503"

            static func retrying(_ attempt: () async throws(Fleet.Error) -> Answer) async throws(Fleet.Error) -> Swift.String {
                try await Fleet.Inventory.retrying(
                    "rule.codes' inventory",
                    from: "https://rule.codes/inventory",
                    option: "--inventory",
                    waits: [.zero, .zero, .zero],
                    attempt
                )
            }

            @Test func `the baseline read of a fork is that of the version it matches now, not of an earlier one`() throws {
                let (first, second) = (Swift.String(repeating: "a", count: 40), Swift.String(repeating: "b", count: 40))
                let text =
                    #"{"placement":[{"repository":"rule-forks/kit","class":"fork","matches":"6.1.0","baseline":"\#(second)","baselines":[{"version":"6.0.1","commit":"\#(first)"},{"version":"6.1.0","commit":"\#(second)"}]}]}"#
                #expect(try Fleet.Inventory(Swift.Array(text.utf8))["rule-forks/kit"]?.baseline == second)
            }

            @Test(.hang) func `a fetch that answers 503 once and then answers well succeeds`() async throws {
                var answers = 0
                let text = try await Self.retrying { () async throws(Fleet.Error) -> Answer in
                    answers += 1
                    guard answers > 1 else {
                        return (nil, Self.unavailable, Fleet.Inventory.transient(status: 22, said: Self.unavailable))
                    }
                    return ("{\"placement\": []}", "", false)
                }
                #expect(text == "{\"placement\": []}")
                #expect(answers == 2)
            }

            @Test(.hang) func `a fetch that always fails is unmeasured after every attempt`() async {
                var answers = 0
                let error = await #expect(throws: Fleet.Error.self) {
                    _ = try await Self.retrying { () async throws(Fleet.Error) -> Answer in
                        answers += 1
                        return (nil, Self.unavailable, true)
                    }
                }
                #expect(answers == Fleet.Inventory.attempts)
                guard case .unmeasured = error else {
                    Issue.record("\(error.map { "\($0)" } ?? "no error") is not unmeasured")
                    return
                }
                #expect("\(error.map { "\($0)" } ?? "")".hasPrefix("UNMEASURED: cannot read rule.codes' inventory"))
            }

            @Test(.hang) func `a refused connection is tried again and then unmeasured`() async {
                var answers = 0
                let error = await #expect(throws: Fleet.Error.self) {
                    _ = try await Self.retrying { () async throws(Fleet.Error) -> Answer in
                        answers += 1
                        let said = "curl ended exited(7): curl: (7) Failed to connect to 127.0.0.1 port 9"
                        return (nil, said, Fleet.Inventory.transient(status: 7, said: said))
                    }
                }
                let text = error.map { "\($0)" } ?? ""
                #expect(answers == Fleet.Inventory.attempts)
                #expect(text.hasPrefix("UNMEASURED: cannot read rule.codes' inventory"))
                #expect(text.contains("\(Fleet.Inventory.attempts) of \(Fleet.Inventory.attempts) attempts"))
            }

            @Test(.hang) func `an answer that says there is nothing is not tried again`() async {
                var answers = 0
                await #expect(throws: Fleet.Error.self) {
                    _ = try await Self.retrying { () async throws(Fleet.Error) -> Answer in
                        answers += 1
                        let said = "curl: (22) The requested URL returned error: 404"
                        return (nil, said, Fleet.Inventory.transient(status: 22, said: said))
                    }
                }
                #expect(answers == 1)
            }

            @Test func `a timeout, a refusal and a server error are tried again`() {
                #expect(Fleet.Inventory.transient(status: 28, said: "curl: (28) Operation timed out"))
                #expect(Fleet.Inventory.transient(status: 7, said: "curl: (7) Failed to connect"))
                #expect(Fleet.Inventory.transient(status: 22, said: Self.unavailable))
                #expect(!Fleet.Inventory.transient(status: 22, said: "curl: (22) The requested URL returned error: 404"))
                #expect(!Fleet.Inventory.transient(status: 3, said: "curl: (3) URL rejected"))
            }

            #if !os(Windows)
                @Test func `the last code of a server that answered decides whether it is asked again`() {
                    func isTransient(_ code: Swift.String) -> Swift.Bool { Fleet.Inventory.transient(status: 22, said: "The requested URL returned error: \(code)") }
                    #expect(["500", "599", "408", "429"].allSatisfy(isTransient))
                    #expect(!["499", "400", "430", "none"].contains(where: isTransient))
                    #expect(!Fleet.Inventory.transient(status: 22, said: "no code"))
                }

                @Test(.hang) func `the waits that are stated stand between the attempts, and one attempt is always made`() async throws {
                    let clock = Fleet.Application.Stage.Still()
                    let error = await #expect(throws: Fleet.Error.self) {
                        _ = try await Fleet.Inventory.retrying("a", from: "b", option: "--c", waits: [5, 10], clock: clock) { () async throws(Fleet.Error) -> Answer in
                            (nil, "no", true)
                        }
                    }
                    #expect(error.map { "\($0)" } == "UNMEASURED: cannot read a from b (3 of 3 attempts): no; give a copy with --c <path>")
                    #expect(clock.slept.withLock { $0 } == [.seconds(5), .seconds(10)])
                    let once = try await Fleet.Inventory.retrying("a", from: "b", option: "--c", waits: [], clock: clock) { () async throws(Fleet.Error) -> Answer in ("text", "", false)
                    }
                    #expect(once == "text")
                    let cancelled = Fleet.Application.Stage.Still(isCancelled: true)
                    await #expect(throws: Fleet.Error.self) {
                        _ = try await Fleet.Inventory.retrying("a", from: "b", option: "--c", waits: [0], clock: cancelled) { () async throws(Fleet.Error) -> Answer in (nil, "no", true) }
                    }
                }

                @Test(.hang)
                func `a page is fetched with curl, and how curl ended is said`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("curl", "case \"$*\" in *good*) printf page;; *refused*) printf 'one\\ntwo\\n' >&2; exit 7;; *' mute') exit 3;; *) kill -KILL $$;; esac")
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root)
                            let good = try Fleet.Inventory.attempt("good", writing: "%{http_code}")
                            #expect(good.text == "page")
                            #expect(!good.again)
                            let refused = try Fleet.Inventory.attempt("refused")
                            #expect(refused.text == nil)
                            #expect(refused.said.hasPrefix("curl ended "))
                            #expect(refused.said.hasSuffix(": one two"))
                            #expect(refused.again)
                            let silent = try Fleet.Inventory.attempt("mute")
                            #expect(silent.said == "curl ended exited(code: 3)")
                            #expect(!silent.again)
                            let killed = try Fleet.Inventory.attempt("killed")
                            #expect(killed.text == nil)
                            #expect(killed.said.hasPrefix("curl ended "))
                            #expect(!killed.again)
                            let error = #expect(throws: Fleet.Error.self) { try Fleet.Inventory.attempt("a\0b") }
                            #expect(error.map { "\($0)" }?.hasPrefix("cannot run curl: ") == true)
                        }
                    }
                    #expect(
                        try stage.calls.prefix(2) == [
                            "curl --fail --silent --show-error --location --max-time 60 --write-out %{http_code} good", "curl --fail --silent --show-error --location --max-time 60 refused",
                        ]
                    )
                }

                @Test(.hang)
                func `the inventory is fetched with the classes census computed, and a copy is read as it is`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write(#"{"placement":[{"repository":"rule-codes/a","class":"atom"}]}"#, to: "placement")
                    try stage.write(#"{"entries":[{"repository":"rule-codes/a","computed":"composition"}]}"#, to: "classes")
                    try stage.tool("curl", "case \"$*\" in *\(Fleet.Inventory.catalogue)) cat '\(stage.root)/classes';; *) cat '\(stage.root)/placement';; esac")
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root)
                            #expect(try await Fleet.Inventory.text("") == #"{"placement":[{"repository":"rule-codes/a","class":"composition"}]}"#)
                            #expect(try await Fleet.Inventory.text("\(root)/placement").contains("atom"))
                            #expect(try await Fleet.Inventory.obtain("\(root)/placement")["rule-codes/a"]?.kind == "atom")
                        }
                    }
                }

                @Test(.hang) func `a check of a fork outlasts census answering 503 for minutes`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write(#"{"placement":[{"repository":"rule-forks/kit","class":"fork"}]}"#, to: "placement")
                    try stage.write(#"{"entries":[]}"#, to: "classes")
                    try stage.tool(
                        "curl",
                        """
                        case "$*" in *\(Fleet.Inventory.catalogue)) cat '\(stage.root)/classes'; exit 0;; esac
                        echo asked >> '\(stage.root)/asked'
                        [ "$(wc -l < '\(stage.root)/asked')" -gt 8 ] || { echo '\(Self.unavailable)' >&2; exit 22; }
                        cat '\(stage.root)/placement'
                        """
                    )
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root)
                            let clock = Fleet.Application.Stage.Still()
                            #expect(try await Fleet.Application.Fork.inventory("", clock: clock)["rule-forks/kit"]?.kind == "fork")
                            #expect(clock.slept.withLock { $0 } == [5, 10, 15, 30, 60, 60, 60, 60].map { .seconds($0) })
                        }
                    }
                }
            #endif
        }
    }
#endif
