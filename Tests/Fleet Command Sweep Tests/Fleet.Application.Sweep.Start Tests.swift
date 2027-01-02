#if Command
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Start {
        @Suite(.instance) struct Test {
            @Test
            func `a pin is named as owner and name in lower case, without the site or .git`() {
                #expect(Fleet.Application.Sweep.Start.normal("https://github.com/Rule-Codes/JSON.git") == "rule-codes/json")
                #expect(Fleet.Application.Sweep.Start.normal("https://github.com/rule-codes/yaml") == "rule-codes/yaml")
            }

            @Test
            func `a moved repository hits the server's graph when it is a pin or this repository`() {
                let pins = ["rule-codes/json", "rule-codes/yaml"]
                #expect(Fleet.Application.Sweep.Start.hit(moved: ["rule-codes/JSON", "rule-codes/other"], pins: pins) == ["rule-codes/json"])
                #expect(Fleet.Application.Sweep.Start.hit(moved: ["rule-codes/.github"], pins: []) == ["rule-codes/.github"])
                #expect(Fleet.Application.Sweep.Start.hit(moved: ["rule-codes/other"], pins: pins).isEmpty)
            }

            @Test
            func `the moved names are read from a JSON array, and from nothing else`() {
                #expect(Fleet.Application.Sweep.Start.names(#"["o/a","o/b"]"#) == ["o/a", "o/b"])
                #expect(Fleet.Application.Sweep.Start.names("").isEmpty)
            }

            @Test
            func `pins that cannot be read are nil`() {
                #expect(Fleet.Application.Sweep.Start.pinned("") == nil)
                #expect(Fleet.Application.Sweep.Start.pinned("work/no such file.resolved") == nil)
            }

            @Test
            func `only the site at the start and one .git at the end are left out of a pin`() {
                typealias Start = Fleet.Application.Sweep.Start
                #expect(Start.normal("HTTPS://GITHUB.COM/A/B.GIT") == "a/b")
                #expect(Start.normal("https://github.com/a/b.git.git") == "a/b.git")
                #expect(Start.normal("https://gitlab.com/a/b") == "https://gitlab.com/a/b")
                #expect(Start.normal("git@github.com:a/b") == "git@github.com:a/b")
                #expect(Start.normal(".git").isEmpty)
            }

            @Test
            func `text that is no JSON is nothing`() {
                #expect(Fleet.Application.Sweep.Start.parsed("{") == nil)
                #expect(Fleet.Application.Sweep.Start.parsed("[1]")?.array?.count == 1)
                #expect(Fleet.Application.Sweep.Start.names("{}").isEmpty)
            }

            #if !os(Windows)
                static let gh = """
                    case "$*" in
                        *POST*refused.yml*) exit 1 ;;
                        *POST*) exit 0 ;;
                        *busy.yml*status=waiting*) echo '{"workflow_runs": [{"id": 7, "display_title": "Sweep", "html_url": "u7"}]}' ;;
                        *named.yml*status=queued*) echo '{"workflow_runs": [{"id": 8, "display_title": "Sweep of named repositories", "html_url": "u8"}]}' ;;
                        *unread.yml*) exit 1 ;;
                        *) echo '{"workflow_runs": []}' ;;
                    esac
                    """

                private static func started(_ stage: Fleet.Application.Stage) throws -> [Swift.String] {
                    let starts = try stage.calls.filter { $0.contains(" POST ") }
                    try stage.write("", to: "calls")
                    return starts
                }

                @Test(.hang)
                func `a sweep with an earlier run still going is left, every other one is started`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("gh", Self.gh)
                    let ended = try await stage.run("sweep", "start", "--workflows", "busy named unread free")
                    let lines = ended.out.split(separator: "\n")
                    #expect(lines == ["busy is still going (u7): not started", "started named", "started unread", "started free"])
                    let asked = try stage.calls.filter { $0.contains("/free.yml/runs?") }
                    #expect(asked.map { $0.split(separator: "=")[1] } == Fleet.Application.Sweep.Start.states.map { "\($0)&per_page" })
                    #expect(
                        try Self.started(stage)
                            == ["named", "unread", "free"].map {
                                "gh api -X POST repos/rule-codes/.github/actions/workflows/\($0).yml/dispatches -f ref=main -f inputs[census]=true"
                            }
                    )
                }

                @Test(.hang)
                func `the server's workflow starts when a pin of it moved, or when its pins cannot be read`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("gh", Self.gh)
                    try stage.write(#"{"pins": [{"location": "https://github.com/rule-codes/JSON.git"}, {"location": "https://github.com/a/b"}]}"#, to: "Package.resolved")
                    let options = ["sweep", "start", "--repository", "o/r", "--ref", "next", "--server", "server", "--moved"]
                    let hit = try await stage.run(options + [#"["rule-codes/json","a/b","a/c"]"#, "--pins", "Package.resolved"])
                    #expect(hit.out == "server: the server's graph moved: rule-codes/json a/b\nstarted server\n")
                    #expect(try Self.started(stage) == ["gh api -X POST repos/o/r/actions/workflows/server.yml/dispatches -f ref=next -f inputs[census]=true"])
                    let missed = try await stage.run(options + [#"["a/c"]"#, "--pins", "Package.resolved"])
                    #expect(missed.out == "server: no moved repository is in the server's graph: not started\n")
                    #expect(try Self.started(stage).isEmpty)
                    let unread = try await stage.run(options + ["[]", "--pins", "gone"])
                    #expect(unread.out == "server: the server's pins could not be read; started\nstarted server\n")
                }

                @Test(.hang)
                func `a sweep that cannot be started is named, the next one is started, and the command ends with 2`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("gh", Self.gh)
                    let ended = try await stage.run("sweep", "start", "--workflows", "refused free", exit: 2)
                    #expect(ended.err == "rule codes sweep start: refused could not be started\n")
                    #expect(ended.out == "started free\n")
                }
            #endif
        }
    }
#endif
