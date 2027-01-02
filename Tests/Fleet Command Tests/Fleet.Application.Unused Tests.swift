#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Command
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Unused {
        @Suite(.instance, .hang) struct Test {
            static func symbol(_ name: Swift.String, in file: Swift.String) -> Swift.String {
                """
                {"kind": {"identifier": "swift.struct", "displayName": "Structure"}, "identifier": {"precise": "s:3Kit\(name.count)\(name)V", "interfaceLanguage": "swift"},
                 "pathComponents": ["\(name)"], "names": {"title": "\(name)"}, "accessLevel": "public", "location": {"uri": "file://\(file)", "position": {"line": 0, "character": 14}},
                 "declarationFragments": [{"kind": "keyword", "spelling": "struct"}, {"kind": "text", "spelling": " "}, {"kind": "identifier", "spelling": "\(name)"}]}
                """
            }

            static func stage() throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", "case \"$*\" in *--enable-all-traits*) [ ! -e \"$TMPDIR/traitless\" ] || exit 1;; esac; printf \"Files written to $TMPDIR/graphs\\r\\n\"")
                try stage.write(#"let package = Package(name: "kit", products: [.library(name: "Kit", targets: ["Kit"])], targets: [.target(name: "Kit")])"#, to: "kit/Package.swift")
                let file = "\(stage.root)/kit/Sources/Kit/Kit.swift"
                let symbols = [symbol("Used", in: file), symbol("Idle", in: file), symbol("Other", in: "\(stage.root)/other.swift")]
                try stage.write(
                    #"{"metadata": {"formatVersion": {"major": 0, "minor": 6, "patch": 0}, "generator": "swift"}, "module": {"name": "Kit", "platform": {}}, "symbols": [\#(symbols.joined(separator: ", "))], "relationships": []}"#,
                    to: "graphs/Kit.symbols.json"
                )
                try stage.write(try stage.text("graphs/Kit.symbols.json").replacing(symbols.joined(separator: ", "), with: "").replacing("\"Kit\"", with: "\"Bare\""), to: "graphs/Bare.symbols.json")
                try stage.write("no graph", to: "graphs/notes.txt")
                func package(_ name: Swift.String, taking other: Swift.String) -> Swift.String {
                    "// swift-tools-version: 6.4\nimport PackageDescription\nlet package = Package(name: \"\(name)\", dependencies: [.package(url: \"https://github.com/rule-codes/\(other)\", branch: \"main\")])\n"
                }
                for (name, taken) in [("user", "kit"), ("stranger", "json"), ("kit", "kit")] {
                    try stage.write(package(name, taking: taken), to: "fleet/\(name)/Package.swift")
                    try stage.write(name == "user" ? "let a = Used()" : "let a = Idle()", to: "fleet/\(name)/Sources/A.swift")
                }
                try stage.write("", to: "fleet/notes/README.md")
                return stage
            }

            static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(["unused", "--fleet", "\(stage.root)/fleet"] + options, exit: code, in: "kit")
            }

            @Test
            func `each option is taken under its name`() throws {
                let options = ["--build", "b", "--fleet", "f", "--json"]
                let command = try Command.parse(Fleet.Application.Unused.self, from: options, initial: .init())
                #expect(command.build == "b" && command.fleet == "f" && command.json)
            }

            @Test
            func `a public name that no package of the fleet spells is unused`() async throws {
                let stage = try Self.stage()
                let last = "kit: 1 of 2 public names (1 of 2 symbols) are used by no other repository of the fleet; dependents in \(stage.root)/fleet: 1\n"
                #expect(try await Self.run(stage).out == "unused\tKit\tIdle\tstruct\n" + last)
                try stage.write("", to: "traitless")
                #expect(
                    try await Self.run(stage, "--json").out == """
                        {"module":"Kit","symbol":"Used","kind":"struct","word":"Used","state":"used","dependents":["user"]}
                        {"module":"Kit","symbol":"Idle","kind":"struct","word":"Idle","state":"unused","dependents":[]}
                        {"package":"kit","dependents":["user"],"symbols":2,"unused symbols":1,"names":2,"unused names":1}

                        """
                )
                let dump = "package --scratch-path .build dump-symbol-graph --skip-synthesized-members --minimum-access-level public"
                #expect(try stage.calls.suffix(2) == ["swift " + dump.replacing(".build ", with: ".build --enable-all-traits "), "swift " + dump])
            }

            @Test
            func `a package or a symbol graph that cannot be read ends with the status 2`() async throws {
                let stage = try Self.stage()
                try stage.write("torn", to: "graphs/Kit.symbols.json")
                #expect(try await Self.run(stage, exit: 2).err.hasPrefix("rule codes unused: Kit.symbols.json is no symbol graph: "))
                try stage.tool("swift", "echo done")
                #expect(try await Self.run(stage, exit: 2).err == "rule codes unused: swift package dump-symbol-graph named no directory\n")
                try stage.tool("swift", "echo out; echo err >&2; exit 1")
                #expect(try await Self.run(stage, exit: 2).err == "rule codes unused: swift package dump-symbol-graph failed: err\nout\n\n")
                try stage.write("let package = 1", to: "kit/Package.swift")
                #expect(try await Self.run(stage, exit: 2).err == "rule codes unused: Package.swift names no package\n")
            }
        }
    }
#endif
