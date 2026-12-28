#if Command && !os(Windows)
    import Byte
    import File_System
    import JSON
    import Fleet
    import Fleet_Guard
    import Fleet_Hook
    import Fleet_Shell
    import Fleet_Shell_Test_Support
    import Testing

    extension Fleet.Guard.Program {
        @Suite struct Test {
            let scratch: Fleet.Shell.Scratch

            init() throws { scratch = try Fleet.Shell.Scratch() }

            private func run(_ arguments: [Swift.String], _ payload: Swift.String) -> Fleet.Hook.Outcome {
                Fleet.Guard.Program(home: scratch.home, folder: scratch.shop).run(arguments) { payload.utf8.map(Byte.init(bitPattern:)) }
            }

            private func payload(_ tool: Swift.String, _ input: [(Swift.String, Swift.String)]) -> Swift.String {
                JSON.object([
                    ("tool_name", .string(tool)), ("tool_input", .object(input.map { ($0.0, JSON.string($0.1)) })), ("cwd", .string(scratch.package)),
                ]).serialize()
            }

            @Test func `a refused command is answered in one object, with exit 0`() throws {
                let outcome = run(["hook", "PreToolUse"], payload("Bash", [("command", "swift package update alpha")]))
                let answer = try JSON.parse(outcome.output)["hookSpecificOutput"]
                #expect(Swift.String(answer["hookEventName"] as JSON?) == "PreToolUse")
                #expect(Swift.String(answer["permissionDecision"] as JSON?) == "deny")
                let reason = Swift.String(answer["permissionDecisionReason"] as JSON?)
                #expect(reason?.hasPrefix("write-guard: `swift package update <name>` moves one package's pin on its own. ") == true)
                #expect(outcome.status == 0 && outcome.error.isEmpty)
            }

            @Test(arguments: ["", "a\u{1}b"])
            func `a folder no file system takes is read as none is stated, and a write under it is still judged`(folder: Swift.String) {
                func call(_ tool: Swift.String, _ input: [(Swift.String, Swift.String)]) -> Swift.String {
                    JSON.object([
                        ("tool_name", .string(tool)), ("tool_input", .object(input.map { ($0.0, JSON.string($0.1)) })), ("cwd", .string(folder)),
                    ]).serialize()
                }
                let read = Fleet.Hook.Call(call("Write", []).utf8.map(Byte.init(bitPattern:)))
                #expect(read?.folder == File.Directory(".") && read?.base == File.Directory("/"))
                let manifest = #".package(url: "https://github.com/a/b", revision: "abc"),"#
                for payload in [
                    call("Write", [("file_path", "Package.resolved"), ("content", "x")]),
                    call("Write", [("file_path", "none/Package.swift"), ("content", manifest)]),
                    call("Bash", [("command", "echo x > Package.resolved")]),
                ] {
                    #expect(run(["hook", "PreToolUse"], payload).output.contains("deny"))
                }
            }

            @Test(arguments: ["", "[]", "not JSON", "{}", #"{"tool_name":"Bash"}"#, #"{"tool_name":"Bash","tool_input":{"command":"ls"}}"#])
            func `an unreadable payload and a harmless call pass in silence`(payload: Swift.String) {
                #expect(run(["hook", "PreToolUse"], payload) == .init())
                #expect(run(["vibe"], payload) == .init())
            }

            @Test(arguments: [[], ["hook"], ["hook", "PostToolUse"], ["other"]] as [[Swift.String]])
            func `other arguments print the usage and end with 64`(arguments: [Swift.String]) {
                let outcome = run(arguments, "")
                #expect(outcome.status == 64)
                #expect(outcome.output.isEmpty && outcome.error.hasPrefix("usage: write-guard hook PreToolUse"))
            }

            @Test func `an edit is judged on the file it changes`() throws {
                let manifest = scratch.package + "/Package.swift"
                func edit(_ old: Swift.String, _ new: Swift.String) -> Fleet.Hook.Outcome {
                    run(["hook", "PreToolUse"], payload("Edit", [("file_path", manifest), ("old_string", old), ("new_string", new)]))
                }
                #expect(edit("branch: \"main\"", "revision: \"abc\"").output.contains("a revision: or exact: requirement pins a dependency"))
                #expect(edit("branch: \"main\"", "branch: \"next\"") == .init())
                #expect(edit("../json", "../yaml") == .init())
            }

            @Test func `a patch that touches Package.resolved is refused`() {
                let patch = "*** Begin Patch\n*** Update File: Package.resolved\n@@\n-a\n+b\n*** End Patch"
                #expect(run(["hook", "PreToolUse"], payload("apply_patch", [("input", patch)])).output.contains("written by SwiftPM, never by hand"))
            }

            @Test(arguments: [
                "git push --force origin main", "git push origin main -f", "git push --force-with-lease", "git -C . push --force", "git filter-repo --path a",
                "sudo ls", "gh auth token", "heroku config:get", "heroku config:get KEY", "heroku auth:token", "rm -rf /", "rm -rf ~", "rm -rf ~/",
                "rm -rf $HOME", "rm -r -f ~/notes", "bash -c 'sudo ls'", "cd Sources; timeout 5 git push -f", "swift package update alpha",
            ])
            func `Vibe is refused in its own form, once`(command: Swift.String) throws {
                for tool in ["file_system.bash", "bash"] {
                    let outcome = run(["vibe"], payload(tool, [("command", command)]))
                    let answer = try JSON.parse(outcome.output)
                    #expect(Swift.String(answer["decision"] as JSON?) == "deny")
                    #expect(Swift.String(answer["reason"] as JSON?)?.hasPrefix("write-guard: ") == true)
                    #expect(outcome.output.split(separator: "\n").count == 1)
                    #expect(outcome.status == 0)
                }
            }

            @Test(arguments: [
                "git push origin main", "git push --follow-tags", "rm -rf build", "rm -f a.txt", "gh auth status", "heroku config", "echo 'git push --force'",
            ])
            func `Vibe passes what is not refused`(command: Swift.String) {
                #expect(run(["vibe"], payload("file_system.bash", [("command", command)])) == .init())
            }

            @Test func `Vibe's write and edit are read as the tools they are`() {
                let resolved = scratch.package + "/Package.resolved"
                #expect(!run(["vibe"], payload("file_system.write_file", [("file_path", resolved), ("content", "{}")])).output.isEmpty)
                #expect(!run(["vibe"], payload("file_system.edit", [("file_path", resolved), ("old_string", "a"), ("new_string", "b")])).output.isEmpty)
            }
        }
    }
#endif
