#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Composition
    import JSON
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Sweep.Harness.Run Tests` {
        typealias Tested = Fleet.Application.Stage.Tested

        static let tool = """
            here=${PWD##*/}
            answer() { if [ -e "$TMPDIR/answers/$1" ]; then . "$TMPDIR/answers/$1"; else return 1; fi; }
            case "$*" in
                *"--deprecations-as-warnings"*)
                    for word; do [ "$last" = --into ] && into=$word; last=$word; done
                    mkdir -p "$into/logs"; answer deprecations; exit 0 ;;
                "codes compose"*) exec "$TMPDIR/bin/composer" "$@" ;;
                "codes lint --report "*)
                    count=2; [ -z "$(git status --porcelain)" ] || count=1
                    answer "lint-$here"
                    [ "$count" = none ] && exit 1
                    finding='{"severity":"warning","rule":{"token":"a rule"}}'; findings=
                    for n in $(seq "$count"); do findings="$findings${findings:+,}$finding"; done
                    echo "{\\"measurements\\":[{\\"engine\\":\\"swift-linter\\",\\"verdict\\":{\\"state\\":\\"findings\\",\\"findings\\":[$findings]}}]}" > "$4" ;;
                *) echo "$2 $here"; answer "change-$here" || echo changed >> Sources.txt ;;
            esac
            """

        static func part(_ names: Swift.String...) async throws -> Tested {
            var part = try Tested()
            let composer = try part.stage.text("bin/rule.sh").split(separator: "\n").filter { !$0.hasPrefix("echo ") }
            try part.stage.write(composer.joined(separator: "\n"), to: "bin/composer.sh")
            try part.stage.tool("rule", Self.tool)
            for name in names { try await Self.add(name, to: &part) }
            return part
        }

        static func add(_ name: Swift.String, to part: inout Tested, node: Swift.String = "") async throws {
            let suite = "\(name.prefix(1).uppercased())\(name.dropFirst())_Tests.S/a()"
            try await part.add(name, [suite], files: ["Sources.txt": "a\n", "A.swift": "    public import B\n"], node: node)
            let suites = part.listed.map { "'\($0)'" }.joined(separator: " ")
            for module in part.listed.map({ $0.prefix { $0 != "_" } }) { try part.stage.write("pass \(suites); close; ran \(part.listed.count)\n", to: "answers/\(module)") }
        }

        static func run(_ part: Tested, tool: Swift.String, _ options: Swift.String..., tested: [Swift.String]? = nil, exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
            try part.lay(tested: tested)
            let root = part.stage.root
            let ended = try await part.stage.run(
                ["sweep", "harness", "p", "--tool", tool, "--work", "\(root)/work", "--rule", "\(root)/bin/rule", "--platform", "linux"] + options,
                exit: code
            )
            return ("\n" + ended.out, ended.err)
        }

        static func lines(_ part: Tested) throws -> [Swift.String: JSON] {
            try Fleet.Application.Sweep.lines("\(part.stage.root)/work/harness-p.jsonl").reduce(into: [:]) { $0[Swift.String($1["name"])] = $1 }
        }

        static func verdict(_ line: JSON?) -> Swift.String { "\(Swift.String(line?["verdict"] ?? .null)): \(Swift.String(line?["reason"] ?? .null))" }

        @Test
        func `fix keeps the change that lowers the count and passes, and throws away the one that does not`() async throws {
            let part = try await Self.part("a", "b", "c")
            try part.stage.write(":\n", to: "answers/change-b")
            try part.stage.write("count=2\n", to: "answers/lint-c")
            let out = try await Self.run(part, tool: "fix").out
            let lines = try Self.lines(part)
            #expect(Self.verdict(lines["a"]) == "kept: built and tested")
            #expect(Swift.String(lines["a"]?["owner"] ?? .null) == "rule-codes")
            #expect(Swift.String(lines["a"]?["sha"] ?? .null).count == 40)
            #expect(Self.verdict(lines["b"]) == "unchanged: the tool changed nothing")
            #expect(Self.verdict(lines["c"]) == "discarded: the count did not fall")
            #expect(try part.stage.text("work/patches/a.patch").contains("+changed\n"))
            #expect(try !part.stage.exists("work/patches/b.patch") && !part.stage.exists("work/patches/c.patch"))
            #expect(out.contains("\na: findings 2 -> 1\nb: unchanged\nc: findings 2 -> 2\n"), "\(out)")
            #expect(out.hasSuffix("discarded\tc\t2 -> 2\tthe count did not fall\nkept\ta\t2 -> 1\tbuilt and tested\nunchanged\tb\t2 -> 2\tthe tool changed nothing\n"))
            #expect(try part.calls("rule", containing: "codes lint --fix").count == 3)
            #expect(try part.calls("rule", containing: "codes compose").count == 1)
            #expect(try part.stage.text("work/harnesslogs/uses.txt").isEmpty)
            #expect(try part.calls("swift", containing: "diagnose-api-breaking-changes").count == 2)
        }

        @Test
        func `a change of the interface, a lint that was not measured and a result that is missing throw a change away`() async throws {
            var part = try await Self.part("a", "b")
            part.state("gone", sha: "")
            try part.stage.write("count=none\n", to: "answers/lint-b")
            try part.stage.write("case \"$PWD\" in */a) echo '1 breaking change detected'; echo 'API breakage: func x() was removed'; exit 1 ;; esac\n", to: "answers/swift")
            try part.stage.write(
                try part.stage.text("bin/swift.sh").replacing("case \"$*\" in\n    --version)", with: "case \"$*\" in\n    *diagnose*) . \"$TMPDIR/answers/swift\"; exit 0 ;;\n    --version)"),
                to: "bin/swift.sh"
            )
            let out = try await Self.run(part, tool: "fix").out
            let lines = try Self.lines(part)
            #expect(Self.verdict(lines["a"]) == "discarded: the public interface changed: func x() was removed")
            #expect(Self.verdict(lines["b"]) == "discarded: a lint was not measured")
            #expect(Self.verdict(lines["gone"]) == "unchanged: the tool changed nothing")
            #expect(out.contains("fetch failed: gone: "))
        }

        @Test
        func `conformances writes with a build folder of its own, and may keep the count`() async throws {
            let part = try await Self.part("a")
            try part.stage.write("count=2\n", to: "answers/lint-a")
            let out = try await Self.run(part, tool: "conformances").out
            #expect(Self.verdict(try Self.lines(part)["a"]) == "kept: built and tested")
            #expect(out.contains("\na: conformances a\n"), "\(out)")
            #expect(try part.calls("rule", containing: "codes conformances --write --build \(part.stage.root)/work/harnesslogs/a.scratch").count == 1)
        }

        @Test
        func `uses builds once with deprecations as warnings, writes the uses and changes nothing`() async throws {
            var part = try await Self.part("a")
            try part.stage.write("x\n", to: "work/fleet/plain/Sources.txt")
            part.members.append("plain")
            try part.stage.write(
                "echo '/w/fleet/a/A.swift:1:2: warning: '\"'\"'x'\"'\"' is deprecated: renamed'; echo '/elsewhere: is deprecated' > \"$into/logs/1.txt\"\n",
                to: "answers/deprecations"
            )
            let out = try await Self.run(part, tool: "uses", "--without-tests", "a", "--without-tests", "other", "--without-traits", "a", "--without-traits", "other").out
            #expect(out.contains("uses of old names: 2\n"))
            #expect(try part.stage.text("work/uses-linux-p.txt") == "/elsewhere: is deprecated\na/A.swift:1:2: warning: 'x' is deprecated: renamed\n")
            let calls = try part.calls("rule")
            #expect(calls.count == 1)
            #expect(calls.first?.contains("/work/fleet/a --without-tests a --without-traits a --deprecations-as-warnings --build --platform linux --into ") == true, "\(calls)")
            #expect(try !part.stage.exists("work/harness-p.jsonl") && !part.stage.exists("work/deprecations"))
        }

        @Test
        func `rename applies the uses of the part and of the fleet, and a map needs no build for them`() async throws {
            let part = try await Self.part("a")
            try part.stage.write("echo '/w/fleet/a/A.swift:1:2: warning: is deprecated'\n", to: "answers/deprecations")
            try part.stage.write("b/B.swift:3:4: warning: is deprecated\n", to: "work/uses/7/uses-linux-1.txt")
            try part.stage.write("no uses\n", to: "work/uses/7/notes.md")
            let out = try await Self.run(part, tool: "rename").out
            let root = part.stage.root
            #expect(out.contains("\na: rename a\n"))
            #expect(try part.stage.text("work/harnesslogs/uses.txt") == "\(root)/work/fleet/a/A.swift:1:2: warning: is deprecated\n\(root)/work/fleet/b/B.swift:3:4: warning: is deprecated\n")
            #expect(try part.calls("rule", containing: "codes rename --log \(root)/work/harnesslogs/uses.txt \(root)/work/fleet/a").count == 1)

            let mapped = try await Self.part("a")
            _ = try await Self.run(mapped, tool: "rename", "--map", "module: A => B; product: C => D")
            #expect(try mapped.stage.text("work/map.txt") == "module: A => B\nproduct: C => D\n")
            #expect(try mapped.calls("rule", containing: "deprecations").isEmpty)
            #expect(try mapped.calls("rule", containing: "uses.txt --map \(mapped.stage.root)/work/map.txt \(mapped.stage.root)/work/fleet/a").count == 1)
        }

        @Test
        func `retire leaves a repository that others use alone, unless the uses of the whole fleet are there`() async throws {
            var part = try await Self.part("low")
            try await Self.add("top", to: &part, node: #""deps": ["low"]"#)
            let out = try await Self.run(part, tool: "retire").out
            let lines = try Self.lines(part)
            #expect(Self.verdict(lines["low"]) == "unchanged: other repositories use it; retire needs the uses of the whole fleet")
            #expect(Self.verdict(lines["top"]) == "kept: built and tested")
            #expect(out.contains("\ntop: rename top; retire top\n"), "\(out)")
            #expect(try part.calls("swift", containing: "diagnose").isEmpty)
            let logs = "\(part.stage.root)/work/harnesslogs"
            #expect(try part.calls("rule", containing: "codes retire --log \(logs)/uses.txt --renamed \(logs)/top.rename.txt \(part.stage.root)/work/fleet/top").count == 1)

            var whole = try await Self.part("low")
            try await Self.add("top", to: &whole, node: #""deps": ["low"]"#)
            try whole.stage.tool("gh", "echo 'low/A.swift:1:1: is deprecated' > \"${9}/uses-1.txt\"")
            let root = whole.stage.root
            try whole.lay()
            let ended = try await whole.stage.run(
                ["sweep", "harness", "p", "--tool", "retire", "--work", "\(root)/work", "--rule", "\(root)/bin/rule", "--uses", "7 8"],
                environment: ["GITHUB_REPOSITORY": "o/r"]
            )
            #expect(ended.err.isEmpty, "\(ended.err)")
            #expect(try whole.calls("gh") == ["7", "8"].map { "gh run download \($0) -R o/r -p uses-* -D \(root)/work/uses/\($0)" })
            #expect(Self.verdict(try Self.lines(whole)["low"]) == "kept: built and tested")
        }

        @Test
        func `an unused public import of a changed repository is lowered, and the part is built once more`() async throws {
            let part = try await Self.part("a", "b")
            for number in 1...2 {
                let red = "state a red x; state b red y; echo \"$TMPDIR/work/fleet/a/A.swift:1:5: error: public import of B was not used [#UnusedImportAccess]\" > \"$into/logs/1.log\"\n"
                try part.stage.write(number == 1 ? red : "state a green; state b green\n", to: "answers/compose-\(number)")
            }
            let out = try await Self.run(part, tool: "rename").out
            #expect(out.contains("imports lowered in: a\nimports lowered; the part is built again\n"), "\(out)")
            #expect(try part.stage.text("work/fleet/a/A.swift") == "    import B\n")
            #expect(try part.stage.text("work/patches/a.patch").contains("+    import B\n"))
            #expect(try part.calls("rule", containing: "codes compose").count == 3)
            #expect(Self.verdict(try Self.lines(part)["a"]) == "kept: built and tested")

            let fixed = try await Self.part("a")
            try fixed.stage.write("state a red x; echo \"$TMPDIR/work/fleet/a/A.swift:1:5: error: [#UnusedImportAccess]\" > \"$into/logs/1.log\"\n", to: "answers/compose")
            _ = try await Self.run(fixed, tool: "fix")
            #expect(try fixed.calls("rule", containing: "codes compose").count == 1)
            #expect(Self.verdict(try Self.lines(fixed)["a"]).hasPrefix("discarded: red: "))
        }

        @Test
        func `what the harness cannot run with is said, and ends it`() async throws {
            let part = try await Self.part("a")
            for (tool, options, said) in [
                ("gone", [], "--tool is fix, uses, rename, retire or conformances, not gone"),
                ("fix", ["--map", "x"], "--map is for the tool rename, not fix"),
                ("fix", ["--configuration", "fast"], "--configuration is debug or release, not fast"),
                ("retire", ["--uses", "7"], "--uses needs GITHUB_REPOSITORY"),
            ] {
                let root = part.stage.root
                let ended = try await part.stage.run(["sweep", "harness", "p", "--work", "\(root)/work", "--tool", tool] + options, exit: 2)
                #expect(ended.err.hasPrefix("rule codes sweep harness: ") && ended.err.contains(said), "\(ended.err)")
            }
            try part.lay()
            let other = try await part.stage.run(["sweep", "harness", "q", "--work", "\(part.stage.root)/work"], exit: 2)
            #expect(other.err.contains("plan.json has no part q"))
            try part.stage.tool("gh", "exit 1")
            let lost = try await part.stage.run(
                ["sweep", "harness", "p", "--work", "\(part.stage.root)/work", "--tool", "retire", "--uses", "7"],
                exit: 2,
                environment: ["GITHUB_REPOSITORY": "o/r"]
            )
            #expect(lost.err.contains("gh cannot download the uses of run 7"))
        }

        @Test
        func `the uses are of a member without its tests too, and a build that left no logs has the uses it printed`() async throws {
            let part = try await Self.part("a", "low")
            try part.stage.write("echo '/w/fleet/low/A.swift:1:2: warning: is deprecated'; rm -r \"$into/logs\"\n", to: "answers/deprecations")
            _ = try await Self.run(part, tool: "uses", tested: ["a"])
            #expect(try part.stage.text("work/uses-linux-p.txt") == "low/A.swift:1:2: warning: is deprecated\n")
            #expect(try part.calls("rule", containing: "/work/fleet/low --without-tests low --deprecations-as-warnings").count == 1)
        }

        @Test
        func `a part that stops gives no results, and its changes are thrown away`() async throws {
            var part = try await Self.part("a", "b")
            part.heads.removeLast()
            try part.stage.write("no JSON", to: "work/list.json")
            let out = try await Self.run(part, tool: "rename", "--map", "module: A => B").out
            let lines = try Self.lines(part)
            #expect(out.contains("\nthe part stopped: "), "\(out)")
            #expect(Self.verdict(lines["a"]) == "discarded: notrun: the part gave no result")
            let unknown: Swift.String = .init(lines["b"]?["sha"] ?? .null)
            #expect(unknown.isEmpty)
            #expect(Swift.String(lines["b"]?["owner"] ?? .null) == "rule-codes")
            #expect(try part.calls("swift", containing: "diagnose-api-breaking-changes HEAD").count == 1)
        }

        @Test
        func `a change that cannot be staged or kept as a patch ends the run`() async throws {
            let torn = try await Self.part("a")
            try torn.stage.write("rm .git/HEAD\n", to: "answers/change-a")
            #expect(try await Self.run(torn, tool: "fix", exit: 2).err.contains("cannot stage the change of a: "))
            let held = try await Self.part("a")
            try held.stage.write("", to: "work/patches/a.patch/file")
            #expect(try await Self.run(held, tool: "fix", exit: 2).err.contains("cannot write the patch of a: "))
        }

        @Test
        func `the last line of a text is its last with a word, and none of a text without`() {
            #expect(Fleet.Application.Sweep.Harness.Run.last("a\nb\n \n") == "b")
            #expect(Fleet.Application.Sweep.Harness.Run.last("\n \n").isEmpty)
        }
    }
#endif
