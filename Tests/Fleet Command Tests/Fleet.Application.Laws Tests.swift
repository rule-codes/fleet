#if Command && os(Linux)
    import Fleet_Command_Test_Support
    import Command
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Laws {
        @Suite(.hang) struct Test {
            typealias Coverage = `Fleet.Application.Coverage Tests`

            static let manifest = """
                let package = Package(
                    name: "kit",
                    products: [.library(name: "Kit", targets: ["Kit"])],
                    targets: [.target(name: "Kit"), .target(name: "Kit Test Support", path: "Tests/Support"), .testTarget(name: "Kit Tests")]
                )
                """

            static let laws = """
                public enum Laws {}
                extension Laws {
                    public static func kept(_ value: some Lawful) -> Bool { true }
                    public static func idle(_ value: some Lawful) -> Bool { true }
                    #if os(macOS)
                        public static func apple(_ value: some Lawful) -> Bool { true }
                    #endif
                }

                """

            static func stage(
                library: Swift.String = "public protocol Lawful { func read() }\npublic protocol Lawless { func read() }\n",
                ran: [(line: Swift.Int, count: Swift.Int)] = [(3, 2), (4, 0)]
            ) throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.tool("swift", Coverage.swift)
                try stage.tool("swiftc", Coverage.compiler)
                try stage.tool("clang", "exit 0")
                try Coverage.toolchain(stage)
                try stage.write(manifest, to: "kit/Package.swift")
                try stage.write(library, to: "kit/Sources/Kit/Kit.swift")
                try stage.write(laws, to: "kit/Tests/Support/Kit.Laws.swift")
                try stage.write("", to: "answers/log")
                try stage.write("0", to: "answers/code")
                let functions = ran.map {
                    #"{"name":"$s\#($0.line)","count":\#($0.count),"filenames":["\#(stage.root)/kit/Tests/Support/Kit.Laws.swift"],"regions":[[\#($0.line),59,\#($0.line),67,0]]}"#
                }
                try stage.write(#"{"data":[{"files":[],"functions":[\#(functions.joined(separator: ","))]}]}"#, to: "answers/export-own")
                return stage
            }

            static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(["laws"] + options, exit: code, in: "kit", environment: ["COVERAGE": "\(stage.root)/answers"])
            }

            @Test
            func `each option is taken under its name`() throws {
                let options = ["--build", "b", "--built", "--json"]
                let command = try Command.parse(Fleet.Application.Laws.self, from: options, initial: .init())
                #expect(command.build == "b" && command.built && command.json)
            }

            @Test
            func `a protocol without a law and a law no test runs make the package red, and are named with their place`() async throws {
                let stage = try Self.stage()
                let shown = try await Self.run(stage, exit: 1)
                #expect(
                    shown.out == """
                        without laws\tLawless\tSources/Kit/Kit.swift:2
                        never executed\tLaws.idle(_:)\tTests/Support/Kit.Laws.swift:4
                        absent\tLaws.apple(_:)\tTests/Support/Kit.Laws.swift:6
                        red: 1 of 2 protocols have no law function; 1 of 3 law functions never executed, 1 absent on this platform; 0 protocols not judged

                        """
                )
                let written = try await Self.run(stage, "--built", "--json", exit: 1)
                #expect(
                    written.out == """
                        {"protocol":"Lawful","file":"Sources/Kit/Kit.swift","line":1,"laws":3,"state":"with laws"}
                        {"protocol":"Lawless","file":"Sources/Kit/Kit.swift","line":2,"laws":0,"state":"without laws"}
                        {"law":"Laws.apple(_:)","file":"Tests/Support/Kit.Laws.swift","line":6,"protocols":["Lawful"],"count":0,"state":"absent"}
                        {"law":"Laws.idle(_:)","file":"Tests/Support/Kit.Laws.swift","line":4,"protocols":["Lawful"],"count":0,"state":"never executed"}
                        {"law":"Laws.kept(_:)","file":"Tests/Support/Kit.Laws.swift","line":3,"protocols":["Lawful"],"count":2,"state":"executed"}
                        {"package":"kit","state":"red","protocols":2,"without laws":1,"not judged":0,"laws":3,"never executed":1,"absent":1}

                        """
                )
                #expect(try stage.calls.count { $0.contains("--enable-code-coverage") } == 1)
            }

            @Test
            func `a package whose laws all ran is green, and one without an open protocol is empty and runs no test`() async throws {
                let green = try Self.stage(library: "public protocol Lawful { func read() }\npublic protocol Marker {}\n", ran: [(3, 1), (4, 1)])
                #expect(
                    try await Self.run(green, exit: 0).out.hasSuffix(
                        "\ngreen: 0 of 1 protocols have no law function; 0 of 3 law functions never executed, 1 absent on this platform; 1 protocols not judged\n"
                    )
                )
                let empty = try Self.stage(library: "public struct Kit {}\n")
                #expect(try await Self.run(empty, exit: 0).out == "empty: kit has no public protocol to judge, 0 not judged\n")
                #expect(
                    try await Self.run(empty, "--json", exit: 0).out == #"{"package":"kit","state":"empty","protocols":0,"without laws":0,"not judged":0,"laws":0,"never executed":0,"absent":0}"#
                        + "\n"
                )
                #expect(try empty.calls.isEmpty)
                let marked = try Self.stage(library: "public protocol Marker { associatedtype Element }\n")
                #expect(
                    try await Self.run(marked, "--json", exit: 0).out == #"{"protocol":"Marker","file":"Sources/Kit/Kit.swift","line":1,"laws":0,"state":"not judged"}"# + "\n"
                        + #"{"package":"kit","state":"empty","protocols":0,"without laws":0,"not judged":1,"laws":0,"never executed":0,"absent":0}"# + "\n"
                )
            }

            @Test
            func `what cannot be judged ends with the status 2 and its reason`() async throws {
                let stage = try Self.stage()
                try stage.write("1", to: "answers/code")
                try stage.write("one\ntwo\n", to: "answers/log")
                #expect(try await Self.run(stage, exit: 2).err == "rule codes laws: UNMEASURED: the tests failed (swift test ended with 1): one two\n")
                #expect(try await Self.run(try Self.stage(), "--built", exit: 2).err == "rule codes laws: UNMEASURED: the tests gave no coverage record\n")
                try stage.write(Self.manifest.replacing("Tests/Support", with: "../support"), to: "kit/Package.swift")
                try stage.write("", to: "support/Laws.swift")
                #expect(try await Self.run(stage, exit: 2).err == "rule codes laws: ../support/Laws.swift is no path inside the package\n")
                try stage.write("let package = 1", to: "kit/Package.swift")
                #expect(try await Self.run(stage, exit: 2).err == "rule codes laws: Package.swift names no package\n")
            }
        }
    }
#endif
