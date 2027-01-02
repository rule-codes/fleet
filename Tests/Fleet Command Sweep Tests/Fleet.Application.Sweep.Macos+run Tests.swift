#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Command
    import Environment
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.hang)
    struct `Fleet.Application.Sweep.Macos+run Tests` {
        typealias Macos = Fleet.Application.Sweep.Macos

        struct Stated: Swift.Codable, Swift.Sendable {
            var task: Swift.String
            var only = ""
            var into = "results/2"
            var event = false
            var isBare = false
        }

        static func scene() async throws -> Scene {
            let scene = try Scene()
            try await scene.program(
                "git",
                """
                case "$1 $2" in "ls-remote -q") [ ! -e "\(scene.root)/hidden" ]; exit ;; esac
                PATH=${PATH#*:}; exec git "$@"
                """
            )
            try await scene.program("sw_vers", "echo ProductVersion: 27")
            try await scene.program("xcodebuild", "echo Xcode 27; [ ! -e \"\(scene.root)/old\" ] || exit 3")
            try await scene.program("sysctl", "echo 8")
            try await scene.program("xcode-select", "echo /Applications/Xcode.app/Contents/Developer")
            try await scene.program(
                "swift",
                """
                case "$*" in
                "package update") [ ! -e "\(scene.root)/unresolved" ] || { echo 'error: no such package'; exit 5; }; echo resolved > Package.resolved ;;
                --version) echo Swift version 6.4 ;;
                test*)
                  echo "$*" >> "\(scene.root)/tests"
                  if [ -e "\(scene.root)/broken" ]; then echo "$PWD/Sources/A.swift:1:2: error: cannot find 'x' in scope"; exit 1; fi
                  if [ "$(grep -c . "\(scene.root)/tests")" = "$(cat "\(scene.root)/failing" 2>/dev/null)" ]; then
                    echo "✘ Test now() failed after 0.1 seconds with 1 issue."; echo "Test run with 2 tests in 1 suite failed after 0.1 seconds."; exit 1
                  fi
                  echo "Test run with 2 tests in 1 suite passed after 0.1 seconds." ;;
                esac
                """
            )
            try await scene.program(
                "rule",
                """
                echo "$*" >> "\(scene.root)/ruled"
                case "$*" in
                *"ci -- source"*) echo '{"report": 1}'; echo 'Sources/A.swift:1:1: error: [rule] a finding' >&2; exit 1 ;;
                *"fork surface"*) echo compared ;;
                *"lint --fix"*) echo fixed; echo more >> a.txt ;;
                esac
                """
            )
            for name in ["kit", "other"] {
                try scene.write("a\n", at: "origin/o/\(name)/a.txt")
                try await scene.run(["git", "init", "--quiet", "--initial-branch=main"], in: "origin/o/\(name)")
                try await scene.run(["git", "config", "uploadpack.allowAnySHA1InWant", "true"], in: "origin/o/\(name)")
                try await scene.run(["git", "config", "uploadpack.allowFilter", "true"], in: "origin/o/\(name)")
                try await scene.commit("origin/o/\(name)")
            }
            return scene
        }

        static func run(_ stated: Stated, in scene: Scene, exits code: Swift.Int32) async throws -> (out: Swift.String, said: Swift.String) {
            let ended = await #expect(
                processExitsWith: .exitCode(code),
                observing: [\.standardOutputContent, \.standardErrorContent]
            ) { [scene = scene as Scene, stated = stated as Stated] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    try Scene.redirect("file://\(scene.root)/origin/")
                    try Environment.write("RUNNER_TEMP", to: scene.root)
                    try Environment.write("GITHUB_RUN_ID", to: "42")
                    try Environment.write("GITHUB_ENV", to: "\(scene.root)/env")
                    try Environment.write("GITHUB_EVENT_PATH", to: stated.event ? "\(scene.root)/event.json" : "")
                    if stated.isBare {
                        for name in ["RUNNER_TEMP", "GITHUB_RUN_ID", "GITHUB_ENV"] { try Environment.write.unset(name) }
                    }
                    var command = Macos(task: stated.task, only: stated.only, into: stated.into.isEmpty ? "" : "\(scene.root)/\(stated.into)", built: "0123456789", rule: "\(scene.root)/bin/rule")
                    try await command.run()
                }
            }
            let result = try #require(ended)
            return (Swift.String(decoding: result.standardOutputContent, as: Swift.UTF8.self), Swift.String(decoding: result.standardErrorContent, as: Swift.UTF8.self))
        }

        @Test
        func `a task that is none is refused`() async throws {
            let scene = try Scene()
            defer { scene.remove() }
            let said = try await Self.run(.init(task: "build"), in: scene, exits: 2).said
            #expect(said == "rule codes sweep macos: --task is one of probe, pkg, rule-source, fork-surface\n")
        }

        @Test
        func `an event that cannot be read ends the command, with the reason`() async throws {
            let scene = try Scene()
            defer { scene.remove() }
            let said = try await Self.run(.init(task: "probe", event: true), in: scene, exits: 2).said
            #expect(said.hasPrefix("rule codes sweep macos: "))
            #expect(said.contains("event.json"))
        }

        @Test
        func `probe runs each program of the toolchain, and exits with the one that failed`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let out = try await Self.run(.init(task: "probe"), in: scene, exits: 0).out
            #expect(out == "===== SUMMARY (probe , exit 0) =====\n----- failed expectations -----\n----- error lines -----\n")
            let log = try scene.text("results/2/log.txt")
            for part in ["$ sw_vers\nProductVersion: 27\n", "$ xcodebuild -version\nXcode 27\n", "$ swift --version\n", "$ sysctl -n hw.ncpu hw.memsize\n", "$ df -h \(scene.root)/w\n"] {
                #expect(log.contains(part), "\(log)")
            }
            #expect(!scene.holds("results/2/errors.txt"))
            #expect(!scene.holds("results/2/log-tail.txt"))
            try scene.write("", at: "old")
            #expect(try await Self.run(.init(task: "probe", into: ""), in: scene, exits: 3).out.isEmpty)
        }

        @Test
        func `pkg tests a package at its commit, and a second run with the same inputs takes the first one's result`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let head = try await scene.run(["git", "rev-parse", "HEAD"], in: "origin/o/kit")
            let short = try await scene.run(["git", "rev-parse", "--short", "HEAD"], in: "origin/o/kit")
            try scene.write(#"{"inputs": {"only": "o/kit"}}"#, at: "event.json")
            let first = try await Self.run(.init(task: "pkg", into: "results/1", event: true), in: scene, exits: 0).out
            #expect(first.hasPrefix("===== SUMMARY (pkg o/kit, exit 0) =====\n"))
            #expect(first.contains("\no/kit \(short)\n"), "\(first)")
            #expect(try scene.text("tests") == "test --enable-all-traits\n")
            #expect(try scene.text("results/1/summary.txt") == first)
            #expect(try scene.text("results/1/log-tail.txt").contains("Test run with 2 tests"))
            #expect(!scene.holds("results/1/log.txt"))
            let inputs = try scene.text("results/1/inputs.txt").split(separator: "\n")
            #expect(inputs == ["arguments: --enable-all-traits", Swift.Substring(head), "Swift version 6.4", "ProductVersion: 27", "resolved"])

            let again = try await Self.run(.init(task: "pkg", only: "o/kit"), in: scene, exits: 0).out
            #expect(try scene.text("tests") == "test --enable-all-traits\n")
            #expect(try scene.text("results/2/log-tail.txt").contains("reused: results/1 measured exactly these inputs"))
            #expect(again.contains("Test run with 2 tests"))

            _ = try await Self.run(.init(task: "pkg", only: "o/kit --repeat 1", into: "results/3"), in: scene, exits: 0)
            #expect(try scene.text("tests") == "test --enable-all-traits\ntest --enable-all-traits\n")
        }

        @Test
        func `pkg runs the built tests again, and counts the runs each test failed in`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            try scene.write("2", at: "failing")
            let out = try await Self.run(.init(task: "pkg", only: "o/kit --repeat 3 --filter Kit"), in: scene, exits: 1).out
            #expect(try scene.text("tests") == "test --enable-all-traits --filter Kit\n" + Swift.String(repeating: "test --skip-build --enable-all-traits --filter Kit\n", count: 2))
            #expect(out.contains("\nrepeat: 1 of 3 runs failed\nrepeat: failed in 1 of 3 runs: now()\nrepeat: run 2 of 3, exit 1\nrepeat: run 3 of 3, exit 0\n"), "\(out)")
            #expect(try scene.text("results/2/log-tail.txt").contains("✘ Test now() failed"))
        }

        @Test
        func `pkg names each error by its place in the checkout, and does not repeat a build that failed`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            try scene.write("", at: "broken")
            _ = try await Self.run(.init(task: "pkg", only: "o/kit --repeat 3"), in: scene, exits: 1)
            #expect(try scene.text("results/2/errors.txt") == "kit/Sources/A.swift:1:2: error: cannot find 'x' in scope\n")
            #expect(try scene.text("tests").split(separator: "\n").count == 1)
            #expect(!scene.holds("results/2/inputs.txt"))
            try scene.write("", at: "unresolved")
            _ = try await Self.run(.init(task: "pkg", only: "o/kit"), in: scene, exits: 5)
            #expect(try scene.text("tests").split(separator: "\n").count == 1)
        }

        @Test
        func `a private repository leaves its counts only, and its name masked`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            try scene.write("", at: "hidden")
            try scene.write("EARLIER=1\n", at: "env")
            let out = try await Self.run(.init(task: "pkg", only: "o/kit"), in: scene, exits: 0).out
            #expect(out == "::add-mask::o/kit\n===== SUMMARY (pkg, run 42, exit 0; a private repository: counts only) =====\nerror lines: 0\nTest run with 2 tests\n")
            #expect(try scene.text("env") == "EARLIER=1\nPRIVATE=1\n")
            #expect(!scene.holds("results"))
        }

        @Test
        func `rule-source lints a repository at its commit, and exits as the lint does`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let head = try await scene.run(["git", "rev-parse", "HEAD"], in: "origin/o/kit")
            let out = try await Self.run(.init(task: "rule-source", only: "o/kit main"), in: scene, exits: 1).out
            #expect(
                try scene.text("ruled")
                    == "codes ci -- source --exit-policy strict --repository o/kit --revision \(head) --root \(scene.root)/w/src/kit --xcode-application /Applications/Xcode.app\n"
            )
            #expect(try scene.text("results/2/report.json") == "{\"report\": 1}\n")
            #expect(try scene.text("results/2/stderr.txt") == "Sources/A.swift:1:1: error: [rule] a finding\n")
            #expect(try scene.text("results/2/rule.txt").hasSuffix(" 0123456\n"))
            #expect(try scene.text("results/2/log.txt").contains("xcode: /Applications/Xcode.app\n"))
            #expect(out.contains("\nrule codes ci source exit 1\n"))
            for only in ["", "o/absent"] { _ = try await Self.run(.init(task: "rule-source", only: only), in: scene, exits: 2) }
            #expect(try scene.text("results/2/log.txt").contains("clone failed: o/absent: git clone\n"))
        }

        @Test
        func `fork-surface compares each fork, and lints a copy of it`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let out = try await Self.run(.init(task: "fork-surface", only: "o/kit o/other@main"), in: scene, exits: 0).out
            #expect(out.contains("\nlint --fix on o/kit: exit 0, 1 files changed in a copy\nlint --fix on o/other@main: exit 0, 1 files changed in a copy\n"), "\(out)")
            #expect(out.contains("\nrule codes fork surface exit 0\n"))
            #expect(try scene.text("results/2/surface.txt") == "compared\n")
            #expect(try scene.text("results/2/lint-kit.txt") == "fixed\n")
            #expect(try scene.text("w/src/kit/a.txt") == "a\n")
            #expect(try scene.text("w/lint/kit/a.txt") == "a\nmore\n")
            _ = try await Self.run(.init(task: "fork-surface"), in: scene, exits: 2)
            #expect(try scene.text("results/2/log.txt") == "fork-surface needs only=owner/repo [owner/repo ...]\n")
            _ = try await Self.run(.init(task: "fork-surface", only: "o/kit o/absent"), in: scene, exits: 2)
        }

        @Test
        func `a package is taken at a branch, a tag or a commit, and one that is not there is named`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let first = try await scene.run(["git", "rev-parse", "HEAD"], in: "origin/o/kit")
            try await scene.run(["git", "branch", "abcdef0"], in: "origin/o/kit")
            try scene.write("b\n", at: "origin/o/kit/a.txt")
            let second = try await scene.commit("origin/o/kit")
            try await scene.run(["git", "tag", "v1"], in: "origin/o/kit")
            try scene.write("c\n", at: "origin/o/kit/a.txt")
            let third = try await scene.commit("origin/o/kit")
            try await scene.run(["git", "reset", "--quiet", "--hard", second], in: "origin/o/kit")
            for (ref, text) in [("abcdef0", "a\n"), ("main", "b\n"), ("v1", "b\n"), (first, "a\n"), (Swift.String(first.prefix(9)), "a\n"), (third, "c\n")] {
                _ = try await Self.run(.init(task: "pkg", only: "o/kit@\(ref) --repeat 1"), in: scene, exits: 0)
                #expect(try scene.text("w/src/kit/a.txt") == text, "\(ref)")
            }
            let absent = Swift.String(repeating: "0", count: 40)
            for (ref, reason) in [("gone", "git clone --branch gone"), (absent, "commit \(absent) is not in o/kit"), ("", "no ref after @")] {
                _ = try await Self.run(.init(task: "pkg", only: "o/kit@\(ref) --repeat 1"), in: scene, exits: 2)
                #expect(try scene.text("results/2/log-tail.txt").contains("clone failed: o/kit@\(ref): \(reason)\n"), "\(ref)")
            }
            _ = try await Self.run(.init(task: "pkg", only: "o/absent@\(absent) --repeat 1"), in: scene, exits: 2)
            #expect(try scene.text("results/2/log-tail.txt").contains("clone failed: o/absent@\(absent): git clone\n"))
        }

        @Test
        func `the command line takes each option, and its help names the tasks`() async throws {
            let words = ["--task", "pkg", "--only", "o/kit", "--work", "w", "--into", "i", "--built", "b", "--rule", "r"]
            let command = try Command.parse(Macos.self, from: words, initial: .init())
            #expect([command.task, command.only, command.work, command.into, command.built, command.rule] == ["pkg", "o/kit", "w", "i", "b", "r"])
            #expect(Macos.configuration.name == "macos")
            #expect(Macos.tasks.allSatisfy(Macos.configuration.discussion.contains))
        }

        @Test
        func `outside a workflow the work goes beside the caller, and a private repository has no run and no mark`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            try scene.write("", at: "hidden")
            let out = try await Self.run(.init(task: "pkg", only: "o/kit", isBare: true), in: scene, exits: 0).out
            #expect(out.contains("===== SUMMARY (pkg, run , exit 0; a private repository: counts only) ====="))
            #expect(scene.holds("w/log.txt"))
            #expect(!scene.holds("env"))
        }

        @Test
        func `the mark of a private repository starts its file, and one that cannot be written is said`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            try scene.write("", at: "hidden")
            _ = try await Self.run(.init(task: "pkg", only: "o/kit"), in: scene, exits: 0)
            #expect(try scene.text("env") == "PRIVATE=1\n")
            try await scene.run(["sh", "-c", "rm env; mkdir env"])
            #expect(try await Self.run(.init(task: "pkg", only: "o/kit"), in: scene, exits: 0).said.hasPrefix("rule codes sweep macos: GITHUB_ENV: "))
        }

        @Test
        func `a run whose inputs cannot all be read is kept for no later one, and runs that all pass exit with 0`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            try await scene.program("sw_vers", "exit 1")
            let out = try await Self.run(.init(task: "pkg", only: "o/kit --repeat 2"), in: scene, exits: 0).out
            #expect(out.contains("\nrepeat: 0 of 2 runs failed\n"), "\(out)")
            #expect(!scene.holds("results/2/inputs.txt"))
        }
    }
#endif
