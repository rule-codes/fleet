#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Macos.Log {
        @Suite(.hang) struct Test {
            typealias Log = Fleet.Application.Sweep.Macos.Log

            @Test
            func `what is said is a line of its own, and nothing is no line`() {
                var log = Log(work: "/w")
                for line in ["a", "", "b\n"] { log.say(line) }
                #expect(log.text == "a\nb\n")
                #expect(log.left == nil)
            }

            @Test
            func `a limit that has passed leaves a second, so that the program is ended and not started without one`() throws {
                #expect(Log(work: "/w", limit: .seconds(-5)).left == .seconds(1))
                #expect(try #require(Log(work: "/w", limit: .seconds(4500)).left) > .seconds(4000))
            }

            @Test
            func `a program's output is said under its command, and the last 400 lines are kept where asked`() async throws {
                let stage = try Fleet.Application.Stage()
                try Fleet.Application.Compose.make("\(stage.root)/logs")
                var log = Log(work: stage.root)
                #expect(try await log.run(["sh", "-c", "echo a; exit 4"]) == 4)
                #expect(log.text == "$ sh -c echo a; exit 4\na\n")
                #expect(try !stage.exists("kept"))
                log.into = "\(stage.root)/kept"
                #expect(try await log.run(["seq", "500"], in: "/") == 0)
                let kept = try stage.text("kept/log-tail.txt").split(separator: "\n", omittingEmptySubsequences: false)
                #expect(kept.count == 400)
                #expect(kept.suffix(2) == ["500", ""])
                #expect(try stage.exists("logs/1.log") && stage.exists("logs/2.log"))
            }

            @Test
            func `a program that is past the limit is ended, and what still ran is named`() async throws {
                let stage = try Fleet.Application.Stage()
                try Fleet.Application.Compose.make("\(stage.root)/logs")
                var log = Log(work: stage.root, limit: .zero)
                let ran = try await log.output(of: ["sh", "-c", "echo a; sleep 600; echo b"])
                #expect(ran.code == -1)
                #expect(ran.text.contains("a\n") && !ran.text.contains("b\n"))
                #expect(ran.text.contains("\nstill running when it was ended:\n") && ran.text.contains("sleep 600"), "\(ran.text)")
            }
        }
    }
#endif
