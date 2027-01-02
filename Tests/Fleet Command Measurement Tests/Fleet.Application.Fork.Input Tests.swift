#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import Path
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Fork
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang, .bug("https://github.com/rule-codes/Issues/issues/442")) struct `Fleet.Application.Fork.Input Tests` {
        typealias Input = Fleet.Application.Fork.Input
        typealias Side = Fleet.Application.Fork.Input.Side

        static let main = """
            import Box

            Same(
                make: { random in random.number(0...99) },
                show: { "\\($0)" },
                causes: [("a multiple of ten", { $0 % 10 == 0 ? $0 + 1 : $0 })],
                operations: [("double", { "\\(double($0))" }), ("half", { try half($0) })]
            ).run()
            """

        static func box(_ double: Swift.String, _ half: Swift.String) -> Swift.String {
            """
            public struct Odd: Error {}
            public func double(_ number: Int) -> Int { \(double) }
            public func half(_ number: Int) throws -> String { \(half) }
            """
        }

        static func sides(_ work: Swift.String, main: Swift.String = Self.main, original: Swift.String, fork: Swift.String) async throws -> (original: Side, fork: Side) {
            try Fleet.Application.Compose.make("\(work)/folder")
            try Fleet.Application.Compose.write(main, at: "\(work)/folder/main.swift")
            var built: [Side] = []
            for (name, source) in [("original", original), ("fork", fork)] {
                let package = "\(work)/\(name)/Box"
                try Fleet.Application.Compose.make("\(package)/Sources/Box")
                try Fleet.Application.Compose.write(source, at: "\(package)/Sources/Box/Box.swift")
                try Fleet.Application.Compose.write(
                    """
                    // swift-tools-version: 5.9
                    import PackageDescription
                    let package = Package(
                        name: "Box",
                        products: [
                            .library(name: "Box", targets: ["Box"]),
                            .library(name: "Box-Static", type: .static, targets: ["Box"]),
                            .library(name: "Box-Dynamic", type: .dynamic, targets: ["Box"]),
                        ],
                        targets: [.target(name: "Box")]
                    )
                    """,
                    at: "\(package)/Package.swift"
                )
                try await Side.lay(package, with: "\(work)/folder", into: "\(work)/\(name)/same")
                built.append(try await Side(built: "\(work)/\(name)/same", seed: 1, until: Swift.ContinuousClock.now.advanced(by: .seconds(600))))
            }
            return (built[0], built[1])
        }

        @Test func `a difference is known by its cause, a fault beside it is a gap, and a trap is an answer`() async throws {
            let stage = try Fleet.Application.Stage()
            defer { Fleet.Application.Sweep.remove(stage.root) }
            let work = "\(stage.root)/work"
            let sides = try await Self.sides(
                work,
                original: Self.box("number * 2", "if number % 2 == 1 { throw Odd() }; return String(number / 2)"),
                fork: Self.box(
                    "number % 10 == 0 ? 0 : number == 33 ? 67 : number * 2",
                    "if number % 2 == 1 { throw Odd() }; precondition(number != 44); return String(number / 2)"
                )
            )
            let gaps = try await Input.gaps(sides, over: 0..<400).gaps
            #expect(gaps.first?.cause == "a multiple of ten")
            let others = gaps.dropFirst()
            #expect(!others.contains { !$0.cause.isEmpty })
            let doubled = others.filter { $0.message.hasSuffix("the input: 33") }
            let halved = others.filter { $0.message.hasSuffix("the input: 44") }
            #expect(!doubled.isEmpty && !halved.isEmpty && doubled.count + halved.count == others.count)
            #expect(!doubled.contains { !$0.message.contains("double: the original gives 66; the fork gives 67") })
            #expect(!halved.contains { !$0.message.contains("half: the original gives 22; the fork ends") })
            let again = try await Input.gaps(sides, over: 0..<400).gaps
            #expect(again == gaps)
        }

        @Test func `a difference that does not come back gets no cause, and shows what both sides gave then`() async throws {
            let stage = try Fleet.Application.Stage()
            defer { Fleet.Application.Sweep.remove(stage.root) }
            let work = "\(stage.root)/work"
            let once = "mkdir(\"\(work)/once\", 0o700) == 0"
            let sides = try await Self.sides(
                work,
                original: Self.box("number * 2", "String(number / 2)"),
                fork: "import Foundation\n"
                    + Self.box("number % 10 == 0 ? 0 : number == 33 ? 67 : number == 44 && \(once) ? 1 : number * 2", "String(number / 2)")
            )
            let gaps = try await Input.gaps(sides, over: 0..<400).gaps
            let gone = gaps.filter { $0.message.contains("did not come back") }
            #expect(gone.count == 1 && gone.allSatisfy { $0.cause.isEmpty })
            #expect(
                gone.first?.message.hasSuffix(
                    "(1 did not come back, 0 of them next to another), double: the original gives 88; the fork gives 1; the input: 44"
                ) == true
            )
            let cause = gaps.filter { !$0.cause.isEmpty }
            #expect(cause.map(\.cause) == ["a multiple of ten"])
            #expect(!Swift.Set(cause.flatMap(\.numbers)).isSuperset(of: gone.flatMap(\.numbers)))
            #expect(gaps.contains { $0.message.hasSuffix("the fork gives 67; the input: 33") })
        }

        @Test func `a program that imports Testing finds its library and answers`() async throws {
            let stage = try Fleet.Application.Stage()
            defer { Fleet.Application.Sweep.remove(stage.root) }
            let work = "\(stage.root)/work"
            let main = """
                import Box
                import Testing

                Same(
                    make: { random in random.number(0...99) },
                    show: { "\\($0)" },
                    causes: [],
                    operations: [("double", { "\\(double($0)) \\(Test.current == nil)" })]
                ).run()
                """
            let sides = try await Self.sides(
                work,
                main: main,
                original: Self.box("number * 2", "String(number / 2)"),
                fork: Self.box("number + number", "String(number / 2)")
            )
            #expect(sides.fork.operations == ["double"])
            let gaps = try await Input.gaps(sides, over: 0..<20).gaps
            #expect(gaps.isEmpty)
        }

        @Test func `a patch of the platform changes the original, and one that does not apply is refused`() async throws {
            let stage = try Fleet.Application.Stage()
            defer { Fleet.Application.Sweep.remove(stage.root) }
            let work = "\(stage.root)/work"
            try Fleet.Application.Compose.make("\(work)/folder")
            try Fleet.Application.Compose.make("\(work)/original")
            try Fleet.Application.Compose.write("one\n", at: "\(work)/original/Box.swift")
            let end = Swift.ContinuousClock.now.advanced(by: .seconds(600))
            #expect(try await !Side.adapt("\(work)/original", with: "\(work)/folder", until: end))
            try Fleet.Application.Compose.write(
                "--- a/Box.swift\n+++ b/Box.swift\n@@ -1 +1 @@\n-one\n+two\n",
                at: "\(work)/folder/\(Side.patch)"
            )
            #expect(try await Side.adapt("\(work)/original", with: "\(work)/folder", until: end))
            #expect(Fleet.CI.Command.text(atPath: "\(work)/original/Box.swift") == "two\n")
            #expect(try Fleet.Application.Sweep.Graph.entries(of: "\(work)/original") == ["Box.swift"])
            await #expect(throws: Fleet::Fleet.Error.self) {
                try await Side.adapt("\(work)/original", with: "\(work)/folder", until: end)
            }
        }

        @Test func `a link in the folder is followed, so the program holds the file it names`() async throws {
            let stage = try Fleet.Application.Stage()
            defer { Fleet.Application.Sweep.remove(stage.root) }
            let work = "\(stage.root)/work"
            try Fleet.Application.Compose.make("\(work)/fork/Box")
            try Fleet.Application.Compose.make("\(work)/fork/Tests")
            try Fleet.Application.Compose.make("\(work)/fork/folder")
            try Fleet.Application.Compose.write(
                "// swift-tools-version: 5.9\nimport PackageDescription\nlet package = Package(name: \"Box\")\n",
                at: "\(work)/fork/Box/Package.swift"
            )
            try Fleet.Application.Compose.write("let shared = 1\n", at: "\(work)/fork/Tests/Shared.swift")
            try Fleet::Fleet.Composition.link(at: "\(work)/fork/folder/Shared.swift", to: "../Tests/Shared.swift")
            try await Side.lay("\(work)/fork/Box", with: "\(work)/fork/folder", into: "\(work)/elsewhere/deeper/same")
            #expect(Fleet.CI.Command.text(atPath: "\(work)/elsewhere/deeper/same/Sources/Shared.swift") == "let shared = 1\n")
        }

        @Test func `the traits the folder states build both sides in place of the default traits`() async throws {
            let stage = try Fleet.Application.Stage()
            defer { Fleet.Application.Sweep.remove(stage.root) }
            let work = "\(stage.root)/work"
            try Fleet.Application.Compose.make("\(work)/folder")
            try Fleet.Application.Compose.write(
                """
                import Box

                Same(
                    make: { random in random.number(0...99) },
                    show: { "\\($0)" },
                    causes: [],
                    operations: [("lid", { _ in lid() })]
                ).run()
                """,
                at: "\(work)/folder/main.swift"
            )
            try Fleet.Application.Compose.write("Lid\n", at: "\(work)/folder/traits")
            var built: [Side] = []
            for (name, answer) in [("original", "open"), ("fork", "shut")] {
                let package = "\(work)/\(name)/Box"
                try Fleet.Application.Compose.make("\(package)/Sources/Box")
                try Fleet.Application.Compose.write(
                    """
                    public func lid() -> String {
                        #if Lid
                            "\(answer)"
                        #else
                            "none"
                        #endif
                    }
                    """,
                    at: "\(package)/Sources/Box/Box.swift"
                )
                try Fleet.Application.Compose.write(
                    """
                    // swift-tools-version: 6.1
                    import PackageDescription
                    let package = Package(
                        name: "Box",
                        products: [.library(name: "Box", targets: ["Box"])],
                        traits: ["Lid"],
                        targets: [.target(name: "Box")]
                    )
                    """,
                    at: "\(package)/Package.swift"
                )
                try await Side.lay(package, with: "\(work)/folder", into: "\(work)/\(name)/same")
                #expect(Fleet.CI.Command.text(atPath: "\(work)/\(name)/same/Sources/traits") == nil)
                built.append(try await Side(built: "\(work)/\(name)/same", seed: 1, until: Swift.ContinuousClock.now.advanced(by: .seconds(600))))
            }
            let gaps = try await Input.gaps((built[0], built[1]), over: 0..<2).gaps
            #expect(gaps.count == 2)
            #expect(gaps.allSatisfy { $0.message.contains("lid: the original gives open; the fork gives shut") })
        }

        typealias Stub = Fleet.Application.Fork.Input.Stub

        private static func gaps(_ body: Swift.String, causes: [Swift.String], over numbers: Swift.Range<Swift.Int>) async throws -> [Fleet.Fork.Input.Gap] {
            let stub = try Stub(body)
            return try await Input.gaps((stub.side("original", causes: causes), stub.side("fork", causes: causes)), over: numbers).gaps
        }

        @Test func `each cause that is needed is named, alone, beside another and beside a refusal`() async throws {
            let gaps = try await Self.gaps(
                """
                first() {
                  if is 1 && ! without 0; then say gives wrong
                  elif is 2 && ! { without 0 && without 2; }; then say gives wrong
                  elif is 6 && ! without 0 && ! without 1; then say gives wrong
                  else say gives "$n"; fi
                }
                second() {
                  if [ "$n" = 3 ]; then say refuses '' "$SIDE has no word"
                  elif is 4; then say refuses 'a | b' "stop"
                  elif [ "$n" = 4 ]; then say refuses 'a' "stop"
                  elif is 5; then say gives wrong
                  else say gives "twice $n"; fi
                }
                """,
                causes: ["x", "y", "z"],
                over: 0..<8
            )
            #expect(
                gaps == [
                    .init(cause: "another message", numbers: [3], message: "another message: 1 inputs, such as 3"),
                    .init(cause: "another result before a refusal", numbers: [4], message: "another result before a refusal: 1 inputs, such as 4"),
                    .init(cause: "x", numbers: [1, 2, 6], message: "x: 3 inputs, such as 1, 2, 6"),
                    .init(cause: "z", numbers: [2], message: "z: 1 inputs, such as 2"),
                    .init(
                        cause: "",
                        numbers: [5],
                        message: "input 5 without any cause, second: the original gives twice 5; the fork gives wrong; the input: number 5"
                    ),
                ]
            )
        }

        @Test func `twenty inputs without a cause are shown in full, and the rest are named`() async throws {
            let gaps = try await Self.gaps(
                "first() { if [ $SIDE = fork ] && { [ $n -ge 30 ] || { [ -n \"$whole\" ] && [ $n -ge 2 ] && [ $n -ne 24 ]; }; }; then say gives wrong; else say gives $n; fi; }",
                causes: ["x"],
                over: 0..<52
            )
            #expect(gaps.map(\.numbers) == (Swift.Array(2..<24) + Swift.Array(25..<52)).map { [$0] })
            #expect(gaps.allSatisfy { $0.cause.isEmpty })
            let (gone, left) = (gaps.prefix(27), gaps.dropFirst(27))
            let near = "(27 did not come back, 27 of them next to another)"
            #expect(gone.first?.message == "input 2 did not come back \(near), first: the original gives 2; the fork gives wrong; the input: number 2")
            #expect(gone.prefix(20).allSatisfy { $0.message.contains("; the input: number ") })
            #expect(gone.dropFirst(20).map(\.message) == gone.dropFirst(20).map { "input \($0.numbers[0]) did not come back \(near)" })
            #expect(left.prefix(20).allSatisfy { $0.message.hasSuffix("the fork gives wrong; the input: number \($0.numbers[0])") })
            #expect(left.dropFirst(20).map(\.message) == ["input 50 differs", "input 51 differs"])
        }

        @Test func `an input that answers less is a gap, with what it gave before a cause was taken out`() async throws {
            let gaps = try await Self.gaps(
                """
                first() { if is 0 && ! without 0; then say gives wrong; else say gives "$n"; fi; }
                second() {
                  if is 0 && without 0; then return
                  elif is 1; then return
                  elif is 2 && [ -n "$whole" ]; then return
                  fi
                  say gives "twice $n"
                }
                """,
                causes: ["x"],
                over: 0..<5
            )
            #expect(
                gaps.map(\.message) == [
                    "input 2 did not come back (1 did not come back, 0 of them next to another)",
                    "input 0 differs with its causes, first: the original gives 0; the fork gives wrong",
                    "input 1 differs",
                ]
            )
        }

        @Test func `an input that differs only until the original answers again is no gap, and one whose fork answer changed is one`() async throws {
            let stub = try Stub(
                """
                first() {
                  if [ -n "$whole" ] && { { [ $SIDE = original ] && [ $n -eq 1 ]; } || { [ $SIDE = fork ] && [ $n -eq 2 ]; } || [ $n -eq 3 -a $SIDE = fork ]; }; then say gives wrong
                  elif [ -n "$whole" ] && [ $SIDE = original ] && [ $n -eq 3 ]; then say gives other
                  else say gives $n; fi
                }
                """
            )
            let found = try await Input.gaps((stub.side("original"), stub.side("fork")), over: 0..<5)
            #expect(found.unsteady == [1])
            #expect(found.gaps.map(\.numbers) == [[2], [3]])
            #expect(found.gaps.allSatisfy { $0.message.contains("(2 did not come back, 2 of them next to another)") })
        }

        @Test func `what a program does not show is left out of the message`() async throws {
            let wrong = "first() { if is 1 || { is 3 && [ -n \"$whole\" ]; }; then say gives wrong; else say gives $n; fi; }\n"
            let blank = try await Self.gaps(wrong + "shown() { :; }", causes: [], over: 0..<5).map(\.message)
            #expect(
                blank == [
                    "input 3 did not come back (1 did not come back, 0 of them next to another), first: the original gives 3; the fork gives wrong; the input: ",
                    "input 1 without any cause, first: the original gives 1; the fork gives wrong; the input: ",
                ]
            )
            let mute = try await Self.gaps(wrong + "if [ -n \"$show\" ]; then echo end; exit; fi", causes: [], over: 0..<3).map(\.message)
            #expect(mute == ["input 1 differs with its causes, first: the original gives 1; the fork gives wrong"])
        }

        @Test func `a program that ends is an answer, and goes on with the operation after it`() async throws {
            let stub = try Stub("second() { is 2 && exit 3; say gives \"twice $n\"; }\nfirst() { is 4 && kill -9 $$; say gives \"$n\"; }")
            let side = stub.side("fork")
            let whole = try await side.answers(over: 0..<6).get()
            #expect(whole.cases.keys.sorted() == Swift.Array(0..<6))
            #expect(whole.cases.values.allSatisfy { $0.count == 2 })
            #expect(whole.cases[2] == [.init(kind: .gives, text: "#2"), .init(kind: .ends, message: "3")])
            #expect(whole.cases[4] == [.init(kind: .ends, message: "137"), .init(kind: .gives, text: "#twice 4")])
            let kept = "\(stub.stage.root)/kept-fork/0"
            #expect(
                try stub.calls("fork") == [
                    "--seed 7 --skip 0 --from 0 --count 6 --keep \(kept)",
                    "--seed 7 --skip 0 --from 3 --count 3 --keep \(kept)",
                    "--seed 7 --skip 1 --from 4 --count 2 --keep \(kept)",
                ]
            )
            #expect(side.texts(of: [1], over: 0..<6).cases == [1: [.init(kind: .gives, text: "1"), .init(kind: .gives, text: "twice 1")]])

            let asked = try await side.answers([(5, [1]), (4, []), (2, [0, 1])], showing: true).get()
            #expect(asked.cases[2] == [.init(kind: .gives, text: "2"), .init(kind: .ends, message: "3")])
            #expect(stub.side("original").texts(of: [1], over: 0..<6).cases.isEmpty)
            #expect(asked.inputs == [2: "number 2", 4: "number 4", 5: "number 5"])
            #expect(
                try stub.calls("fork").dropFirst(3) == [
                    "--seed 7 --skip 0 --cases 2:0.1,4:,5:1 --show", "--seed 7 --skip 0 --cases 4:,5:1 --show", "--seed 7 --skip 1 --cases 4:,5:1 --show",
                ]
            )
        }

        @Test func `a program that ends after its last answer is not asked again`() async throws {
            let stub = try Stub("second() { say gives $n; is 2 && exit 3; }")
            let answers = try await stub.side("fork").answers(over: 0..<3).get()
            #expect(answers.cases.mapValues(\.count) == [0: 2, 1: 2, 2: 2])
            #expect(try stub.calls("fork").count == 1)
        }

        @Test func `many inputs are asked in parts, and each part is answered`() async throws {
            #expect(Side.parts(of: 5..<2_505) == [5..<1_005, 1_005..<2_005, 2_005..<2_505])
            #expect(Side.parts(of: 0..<1_000) == [0..<1_000])
            let stub = try Stub("")
            let side = stub.side("original")
            let whole = try await side.answers(over: 5..<2_105).get()
            #expect(whole.cases.keys.sorted() == Swift.Array(5..<2_105))
            #expect(try stub.calls("original").count == 3)
            #expect(side.texts(of: [1_500, 2_104], over: 5..<2_105).cases.keys.sorted() == [1_500, 2_104])
            _ = try await side.answers(over: 5..<2_105).get()
            #expect(side.texts(of: [1_500], over: 5..<2_105).cases[1_500]?.count == 2)
            let some = try await side.answers((0..<401).map { ($0, []) }).get()
            #expect(some.cases.keys.sorted() == Swift.Array(0..<401))
            #expect(try stub.calls("original").count == 9)
        }

        @Test func `a program that cannot be run or has no time left is an error that says how far it came`() async throws {
            let stub = try Stub("first() { is 1 && exec sleep 600; say gives $n; }")
            func failure(_ side: Side) async -> Swift.String {
                do throws(Fleet::Fleet.Error) { return "\(try await side.answers(over: 0..<3).get())" } catch { return "\(error)" }
            }
            let late = await failure(stub.side("original", seconds: -1))
            #expect(late.contains("the time was up; \(stub.stage.root)/Same: 0 of 3 inputs answered, no end of the process"))
            #expect(try !stub.stage.exists("calls-original"))
            var slow = "0 of 3 inputs answered"
            for seconds in [3.0, 15, 60] where slow.contains("0 of 3 inputs answered") { slow = await failure(stub.side("fork", seconds: seconds)) }
            #expect(slow.contains("the time was up; \(stub.stage.root)/Same: 1 of 3 inputs answered"))
            let long = await failure(stub.side("original", more: ["LONG=" + Swift.String(repeating: "a", count: 1 << 22)]))
            #expect(long.contains("cannot run \(stub.stage.root)/Same"))
            try stub.stage.write("", to: "kept-file")
            let side = stub.side("file/below")
            #expect(await failure(side).contains("kept-file"))
        }

        @Test func `the inputs start at 0 or later, and there is at least one`() throws {
            #expect(try Input.numbers(from: 0, count: 1) == 0..<1)
            #expect(try Input.numbers(from: 5, count: 10) == 5..<15)
            #expect(try Input.numbers(from: .max - 1, count: 1) == (.max - 1)..<(.max))
            for (first, count) in [(-1, 5), (0, 0), (5, -2), (.max, 1), (1, .max), (.min, .min)] {
                #expect(throws: Fleet::Fleet.Error.self) { try Input.numbers(from: first, count: count) }
            }
        }

        @Test func `the program takes each library once, the default traits, and none of the folder's own files`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.write(
                """
                // swift-tools-version: 6.1
                import PackageDescription
                let package = Package(
                    name: "Box",
                    products: [
                        .library(name: "Box", targets: ["Box"]),
                        .library(name: "Box-Static", type: .static, targets: ["Box"]),
                        .library(name: "Lid", type: .static, targets: ["Lid"]),
                        .executable(name: "open", targets: ["Open"]),
                    ],
                    traits: ["B", "A", "C", .default(enabledTraits: ["B", "A"])],
                    targets: [.target(name: "Box"), .target(name: "Lid"), .executableTarget(name: "Open")]
                )
                """,
                to: "Box/Package.swift"
            )
            for file in ["main.swift", "original-linux.patch", "original-macos.patch", "original-windows.patch"] { try stage.write("", to: "folder/\(file)") }
            try await Side.lay("\(stage.root)/Box", with: "\(stage.root)/folder", into: "\(stage.root)/laid")
            let manifest = try stage.text("laid/Package.swift")
            #expect(manifest.contains(#"[.package(path: "\#(stage.root)/Box", traits: ["A", "B"])]"#))
            #expect(manifest.contains(#"dependencies: [.product(name: "Box", package: "Box"), .product(name: "Lid", package: "Box")]"#))
            let files = try await Fleet.Application.Sweep.Lint.run(["ls", "\(stage.root)/laid/Sources"])
            #expect(files.out == "Fleet.Same.swift\nmain.swift\n")
        }
    }

    extension `Fleet.Application.Fork.Input Tests` {
        @Suite struct Command {
            static let manifest =
                "// swift-tools-version: 5.9\nimport PackageDescription\nlet package = Package(name: \"Box\", products: [.library(name: \"Box\", targets: [\"Box\"])], targets: [.target(name: \"Box\")])\n"

            static func stage(
                _ body: Swift.String,
                isHeld: Swift.Bool = true,
                listed: [Swift.String] = [],
                build: Swift.String = "exit 0",
                products: Swift.String = "echo \"$PWD/bin\""
            ) async throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.write(Stub.program("SIDE=$(basename \"$(dirname \"$(dirname \"$0\")\")\")\nSIDE=${SIDE%%-of-*}\n" + body), to: "same.sh")
                try stage.tool(
                    "swift",
                    """
                    case "$*" in
                      "build -c release") mkdir bin; cp "$STAGE/same.sh" bin/Same; chmod +x bin/Same; \(build);;
                      *--show-bin-path*) \(products);;
                      *) exec "$REAL" "$@";;
                    esac
                    """
                )
                for side in ["upstream", "fork"] {
                    try stage.write(manifest, to: "\(side)/Package.swift")
                    try stage.write("public let box = 1\n", to: "\(side)/Sources/Box/Box.swift")
                }
                let excludes = listed.map { #"{"what": ["\#($0)"], "reason": "on purpose", "detail": "it is meant so", "kind": "input"}"# }.joined(separator: ", ")
                if isHeld { try stage.write("", to: "fork/Tests/Same Input/main.swift") }
                _ = try await stage.repository("upstream", tags: ["1.0.0"])
                _ = try await stage.repository("fork", origin: "https://github.com/rule-forks/a-box")
                try stage.write(
                    #"{"placement": [{"repository": "rule-forks/a-box", "class": "fork", "upstream": "\#(stage.root)/upstream", "matches": "1.0.0", "excludes": [\#(excludes)]}]}"#,
                    to: "inventory.json"
                )
                return stage
            }

            static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32) async throws -> Fleet.Application.Stage.Ended {
                let real = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "command -v swift"]).out.filter { !$0.isNewline }
                return try await stage.run(
                    ["fork", "input", "--inventory", "\(stage.root)/inventory.json", "--work", "\(stage.root)/work", "--output", "\(stage.root)/gaps"] + options,
                    exit: code,
                    in: "fork",
                    environment: ["REAL": real, "STAGE": stage.root]
                )
            }

            @Test
            func `a fork without the folder has nothing to compare, and one that answers alike has no gap`() async throws {
                let none = try await Self.run(try await Self.stage("", isHeld: false), exit: 0)
                #expect(none.out == "rule codes fork input: rule-forks/a-box holds no Tests/Same Input/main.swift, so nothing was compared\n")
                let stage = try await Self.stage("", listed: ["x"])
                let alike = try await Self.run(stage, "--count", "3", "--from", "4", "--seed", "9", "--minutes", "5", ".", exit: 0)
                #expect(alike.out.hasPrefix("rule codes fork input: rule-forks/a-box@"))
                #expect(
                    alike.out.contains(" beside \(stage.root)/upstream 1.0.0: 3 inputs from 4 on of seed 9, 2 operations, 0 inputs differ, 0 accepted causes, 0 gaps, 0 listed without an input, in ")
                )
                #expect(try stage.text("gaps").isEmpty)
            }

            @Test
            func `a listed cause is accepted, and an input without one is a gap`() async throws {
                let body = "first() { if is 1 && ! without 0; then say gives wrong; else say gives $n; fi; }"
                let accepted = try await Self.run(try await Self.stage(body, listed: ["x"]), "--count", "3", exit: 0)
                #expect(accepted.out.hasPrefix("input (listed): x: 1 inputs, such as 1\n"))
                #expect(accepted.out.contains(" 1 inputs differ, 1 accepted causes, 0 gaps, "))
                let stage = try await Self.stage(body + "\nsecond() { if is 2; then say gives wrong; else say gives $n; fi; }", listed: ["x"])
                let ended = try await Self.run(stage, "--count", "3", exit: 1)
                #expect(ended.out.contains("\ninput: input 2 without any cause, second: the original gives 2; the fork gives wrong; the input: number 2\n"))
                #expect(ended.out.contains(" 2 inputs differ, 1 accepted causes, 1 gaps, "))
                let gaps = try stage.text("gaps").split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                #expect(gaps.map { Swift.String($0["symbol"]) } == ["x", "input 2"])
                #expect(gaps.map { Swift.Bool($0["listed"]) } == [true, false])
            }

            @Test
            func `inputs that only the original answers otherwise are counted and are no gap`() async throws {
                let body = "first() { if [ $SIDE = original ] && [ -n \"$whole\" ] && [ $n -eq 1 ]; then say gives wrong; else say gives $n; fi; }"
                let ended = try await Self.run(try await Self.stage(body), "--count", "3", exit: 0)
                #expect(ended.out.hasPrefix("rule codes fork input: 1 inputs differed only until the original answered again, so they are no gap of the fork\n"))
                #expect(ended.out.contains(" 0 inputs differ, 0 accepted causes, 0 gaps, "))
            }

            @Test
            func `a listed cause that ten thousand inputs do not show is a gap, and the original takes its patch first`() async throws {
                let stage = try await Self.stage("", listed: ["x"])
                try stage.write("--- a/Sources/Box/Box.swift\n+++ b/Sources/Box/Box.swift\n@@ -1 +1 @@\n-public let box = 1\n+public let box = 2\n", to: "fork/Tests/Same Input/\(Side.patch)")
                let ended = try await Self.run(stage, "--count", "10000", exit: 1)
                #expect(ended.out.hasPrefix("rule codes fork input: the original takes \(Side.patch) first\n"))
                #expect(ended.out.contains(" 0 accepted causes, 0 gaps, 1 listed without an input, "))
                #expect(ended.out.split(separator: "\n").count == 3)
                #expect(try stage.text("gaps").split(separator: "\n").count == 1)
            }

            @Test(.bug("https://github.com/rule-codes/fleet/issues/162"))
            func `the program builds where the clone's folder is named as a side is`() async throws {
                for clone in ["fork", "original"] {
                    let stage = try Fleet.Application.Stage()
                    defer { Fleet.Application.Sweep.remove(stage.root) }
                    for side in ["upstream", clone] {
                        try stage.write(Self.manifest, to: "\(side)/Package.swift")
                        try stage.write("public let box = 1\n", to: "\(side)/Sources/Box/Box.swift")
                    }
                    try stage.write(
                        """
                        import Box

                        Same(
                            make: { random in random.number(0...9) },
                            show: { "\\($0)" },
                            causes: [],
                            operations: [("add", { "\\($0 + box)" })]
                        ).run()
                        """,
                        to: "\(clone)/Tests/Same Input/main.swift"
                    )
                    _ = try await stage.repository("upstream", tags: ["1.0.0"])
                    let folder = try Fleet.Application.Compose.path(clone)
                    _ = try await stage.repository(folder, origin: "https://github.com/rule-forks/a-box")
                    try stage.write(
                        #"{"placement": [{"repository": "rule-forks/a-box", "class": "fork", "upstream": "\#(stage.root)/upstream", "matches": "1.0.0"}]}"#,
                        to: "inventory.json"
                    )
                    let ended = try await stage.run(
                        ["fork", "input", "--inventory", "\(stage.root)/inventory.json", "--work", "\(stage.root)/work", "--count", "3"],
                        exit: 0,
                        in: folder
                    )
                    #expect(ended.out.contains(" 3 inputs from 0 on of seed 1, 1 operations, 0 inputs differ, "))
                }
            }

            @Test
            func `what stops the comparison is told, with the exit status 2`() async throws {
                let stage = try await Self.stage("")
                #expect(try await Self.run(stage, "--count", "0", exit: 2).err.contains("rule codes fork input: "))
                try stage.write(#"{"placement": []}"#, to: "inventory.json")
                #expect(try await Self.run(stage, exit: 2).err.contains("states no fork rule-forks/a-box"))
                let broken = try await Self.stage("", build: "echo 'Box.swift:1:1: error: no box'; exit 1")
                let failed = try await Self.run(broken, exit: 2)
                #expect(failed.err.contains("the program does not build: "))
                #expect(failed.err.contains("no box"))
                #expect(failed.err.contains("/build.log"))
                let silent = try await Self.run(try await Self.stage("", build: "exit 7"), exit: 2)
                #expect(silent.err.contains("the program does not build: \(Process.Status.exited(code: 7)); see "))
                let unnamed = try await Self.stage("", products: "echo nowhere")
                #expect(try await Self.run(unnamed, exit: 2).err.contains("swift build names no folder of products"))
                let mute = try await Self.stage("", build: "printf '#!/bin/sh\\necho mute >&2; exit 5\\n' > bin/Same")
                #expect(try await Self.run(mute, exit: 2).err.contains("the program names no operation and ended 5: mute"))
            }
        }
    }
#endif
