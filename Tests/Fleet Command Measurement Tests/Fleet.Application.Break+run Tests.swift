#if Command && os(Linux)
    import Cardinal
    import Tagged
    import Text
    import Fleet_Command_Test_Support
    import Test_Apple_Stream
    import Test
    import Path
    import Test_Coverage
    import Test_Mutation
    import Source_Identity
    import Command
    import Git
    import JSON
    import Fleet
    import Fleet_Limits
    import Fleet_Reason
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang)
    struct `Fleet.Application.Break+run Tests` {
        typealias Scene = Fleet.Application.Allocations.Scene
        typealias Trial = Fleet.Application.Break.Trial

        static let source = """
            public enum Kit {
                public static func isLong(_ length: Int) -> Bool { length > 10 }
                public static func isWide(_ width: Int) -> Bool { width > 20 }
                public static func size() -> Int { 7 }
            }

            """

        static let manifest = Scene.manifest.replacing("name: \"Kit\")]", with: "name: \"Kit\", swiftSettings: [.treatAllWarnings(as: .error)])]")

        static func left(in copy: Swift.String) throws -> [Swift.String] {
            try Fleet.Application.Sweep.Graph.entries(of: copy).filter { $0.hasPrefix("times") || $0.hasPrefix("events") }
        }

        static func dump(_ targets: [(name: Swift.String, type: Swift.String)]) -> Swift.String {
            let written = targets.map { #"{"name": "\#($0.name)", "type": "\#($0.type)", "dependencies": [], "exclude": [], "settings": []}"# }
            return #"echo '{"name": "kit", "toolsVersion": {"_version": "6.4.0"}, "dependencies": [], "products": [], "targets": [\#(written.joined(separator: ", "))]}'"#
        }

        static func scene(runner: Swift.String, _ scripts: [Swift.String: Swift.String] = [:]) async throws -> Scene {
            let scene = try await Scene([
                "Package.swift": Self.manifest, "Sources/Kit/Kit.swift": Self.source, "Sources/Kit/Generated/Made.swift": "public func made(_ a: Int) -> Bool { a > 1 }\n",
                "Sources/Kit/Plain.swift": "public struct Plain {}\n", "Tests/Kit Tests/A.swift": "import Kit\n",
            ])
            let functions = [(line: 2, columns: (55, 69), count: 3), (3, (54, 67), 1), (4, (38, 43), 0)].map { line, columns, count in
                #"{"name": "$s3Kit\#(line)", "count": \#(count), "filenames": ["\#(scene.checkout)/Sources/Kit/Kit.swift"], "regions": [[\#(line), \#(columns.0), \#(line), \#(columns.1), \#(count), 0, 0, 0]]}"#
            }
            let gone = #"{"name": "$s3Kit5", "count": 0, "filenames": ["\#(scene.checkout)/Sources/Kit/Gone.swift"], "regions": [[1, 1, 1, 9, 0, 0, 0, 0]]}, "#
            try Fleet.Application.Compose.write(#"{"data": [{"files": [], "functions": [\#(gone)\#(functions.joined(separator: ", "))]}]}"#, at: "\(scene.root)/record.json")
            try Fleet.Application.Compose.write("#!/bin/bash\n\(runner)\n", at: "\(scene.root)/runner")
            for folder in ["lib/swift", "binaries"] { try Fleet.Application.Allocations.create("\(scene.root)/\(folder)") }
            for file in ["Kit Tests-test-runner", "Kit Tests.so"] { try Fleet.Application.Compose.write("", at: "\(scene.root)/binaries/\(file)") }
            try await scene.stand(in: "llvm-profdata", "#!/bin/sh\n")
            try await scene.stand(in: "llvm-cov", "#!/bin/sh\ncat \"\(scene.root)/coverage.json\"\n")
            try scene.answer(
                [
                    "dump-package": Self.dump([("Kit", "regular"), ("Kit Tests", "test")]),
                    "test": """
                    cp "$root/record.json" "$root/coverage.json"
                    mkdir -p "${LLVM_PROFILE_FILE%/*}"; : > "$LLVM_PROFILE_FILE"
                    """,
                    "-print-target-info": #"echo "  \"runtimeResourcePath\": \"$root/lib/swift\",""#,
                    "binaries": #"echo "$root/binaries""#,
                    "build": """
                    while [ "$1" != --package-path ]; do [ "$1" = -c ] && configuration=$2; shift; done
                    grep -o '__testMutation([0-9]*' "$2/Sources/Kit/Kit.swift" | sort -u | wc -l >> "$root/written"
                    folder="$2/.build/out/Products/${configuration^}"
                    mkdir -p "$folder"; cp "$root/runner" "$folder/Kit Tests-test-runner"; chmod +x "$folder/Kit Tests-test-runner"
                    """,
                ].merging(scripts) { $1 }
            )
            return scene
        }

        struct Stated: Swift.Codable, Swift.Sendable {
            var unrun = false
            var json = false
            var since = ""
            var build = ".build"
            var exported = false
            var state = false
            var targets: [Swift.String] = []
            var files: [Swift.String] = []
        }

        static func run(_ stated: Stated, in scene: Scene, exits code: Swift.Int32) async throws -> (lines: [Swift.String], said: Swift.String) {
            let ended = await #expect(
                processExitsWith: .exitCode(code),
                observing: [\.standardOutputContent, \.standardErrorContent]
            ) { [scene = scene as Scene, stated = stated as Stated] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    var command = Fleet.Application.Break(build: stated.build, unrun: stated.unrun, json: stated.json, since: stated.since, targets: stated.targets, exported: stated.exported)
                    command.files = stated.files
                    command.reasons = "\(scene.root)/none.json"
                    command.state = stated.state
                    command.repository = "rule-codes/kit"
                    try await command.run()
                }
            }
            let result = try #require(ended)
            let output = Swift.String(decoding: result.standardOutputContent, as: Swift.UTF8.self)
            return (output.split(separator: "\n").map(Swift.String.init), Swift.String(decoding: result.standardErrorContent, as: Swift.UTF8.self))
        }

        @Test
        func `a file that is named and not measured is refused by its name`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            let (_, said) = try await Self.run(.init(files: ["Sources/Kit/Gone.swift"]), in: scene, exits: 2)
            #expect(said.contains("no source file that is measured is named Sources/Kit/Gone.swift"), "\(said)")
        }

        @Test
        func `each gap is printed with its place, and a recorded reason beside the gap it covers`() async throws {
            let scene = try await Self.scene(runner: #"[ "$TEST_MUTATION" != 1 ]"#)
            defer { scene.remove() }
            let breaks = Test::Test.Mutation.Source(Self.source, file: "Sources/Kit/Kit.swift").mutations
            let long = try #require(breaks.first { $0.change == "`length > 10` returned false" }?.identity)
            try scene.write([
                "Tests/Fixtures/Reasons.json": #"[{"place": "\#(long.name)", "digest": "\#(long.digest)", "claim": "unnoticeable", "reason": "10 never comes", "writer": 1}]"#
            ])
            let (lines, _) = try await Self.run(.init(), in: scene, exits: 0)
            #expect(lines.contains { $0.hasPrefix("unrun\tSources/Kit/Kit.swift:4:38-4:43\t") && $0.hasSuffix("\tno reason") }, "\(lines)")
            #expect(lines.contains { $0.hasPrefix("1 of 3 stretches never ran, 1 of them not inside another, 0 of those with a reason that counts; ") })
            #expect(lines.contains("reasoned\tSources/Kit/Kit.swift:2\t`length > 10` returned false\t10 never comes"))
            #expect(lines.contains("reasons that count: 1; that do not: 0"))
            let (rows, _) = try await Self.run(.init(state: true), in: scene, exits: 0)
            #expect(rows.count == 1 && rows[0].hasPrefix(#"{"report":"break","repository":"rule-codes/kit","path":"Sources/Kit/Kit.swift "#), "\(rows)")
            let copy = "\(scene.checkout)/.build/break/kit"
            #expect(try Self.left(in: copy).isEmpty)
            #expect(Fleet.CI.Command.text(atPath: "\(scene.checkout)/Package.swift")?.contains(".treatAllWarnings(as: .error)") == true)
            #expect(Fleet.CI.Command.text(atPath: "\(copy)/Package.swift") == Test::Test.Mutation.Switch.manifest(Self.manifest))
            #expect(Fleet.CI.Command.text(atPath: "\(copy)/Sources/Kit/\(Test::Test.Mutation.Switch.file)") == Test::Test.Mutation.Switch.source)
            #expect(lines.last?.hasPrefix("2 breaks: 0 refused by the compiler, 1 noticed, 0 stopped by a limit, 0 unnoticed, 1 with a reason that counts; 1 builds used ") == true, "\(lines)")
        }

        @Test
        func `in JSON each gap is an object, and the last one has the totals`() async throws {
            let scene = try await Self.scene(runner: #"[ "$TEST_MUTATION" != 1 ]"#)
            defer { scene.remove() }
            let (lines, _) = try await Self.run(.init(json: true), in: scene, exits: 0)
            let objects = try lines.map { try JSON.parse($0) }
            let gap = try #require(objects.first { Swift.String($0["list"] as JSON?) == "unrun" })
            #expect(["state", "check", "file", "kind"].map { Swift.String(gap[$0]) } == ["place", "break", "Sources/Kit/Kit.swift", "unrun"])
            #expect(["line", "column", "last line", "last column"].map { Swift.Int(gap[$0]) } == [4, 38, 4, 43])
            let unnoticed = try #require(objects.first { Swift.String($0["list"] as JSON?) == "unnoticed" })
            #expect(Swift.String(unnoticed["code"]) == "public static func isLong(_ length: Int) -> Bool { length > 10 }")
            let closing = try #require(objects.last)
            #expect(["places", "reasons that count", "reasons that do not count"].map { Swift.Int(closing[$0]) } == [2, 0, 0])
            #expect(["unrun", "unnoticed"].map { Swift.Int(closing["places per list"][$0]) } == [1, 1])
            #expect(lines.contains { $0.hasPrefix(#"{"stretches":3,"unrun":1,"outermost":1,"unrun with a reason":0,"coverage processor":"#) })
            #expect(
                lines.contains { $0.contains(#""list":"unnoticed""#) && $0.contains(#""change":"`length > 10` returned false""#) && $0.hasSuffix(#""recorded":"no reason"}"#) }
            )
            #expect(lines.last?.hasPrefix(#"{"breaks":2,"refused":0,"tried":2,"noticed":1,"stopped":0,"unnoticed":1,"reasoned":0,"builds":1,"#) == true)
        }

        @Test(arguments: [false, true])
        func `a target in no product is broken as well, and one that the tests are built without or that is not Swift is named`(json: Swift.Bool) async throws {
            let targets = [("Kit", "regular"), ("Inner", "regular"), ("Kit Macro", "macro"), ("CKit", "regular"), ("Names", "regular"), ("Kit Test Support", "regular"), ("Kit Tests", "test")]
            let scene = try await Self.scene(runner: "exit 0", ["dump-package": Self.dump(targets)])
            defer { scene.remove() }
            try scene.write([
                "Sources/Inner/Inner.swift": "func isHigh(_ height: Int) -> Bool { height > 30 }\nfunc depth() -> Int { 8 }\n", "Sources/Kit Macro/Macro.swift": "func expanded() -> Int { 1 }\n",
                "Sources/CKit/kit.c": "int kit(void) { return 1; }\n", "Sources/Names/Names.swift": "enum Names {}\n", "Sources/Kit Test Support/Support.swift": "func help() -> Int { 1 }\n",
            ])
            let inner = [(1, 36, 51, 2), (2, 21, 26, 0)].map { line, start, end, count in
                #"{"name": "$s5Inner\#(line)", "count": \#(count), "filenames": ["\#(scene.checkout)/Sources/Inner/Inner.swift"], "regions": [[\#(line), \#(start), \#(line), \#(end), \#(count), 0, 0, 0]]}"#
            }
            let record = try #require(Fleet.CI.Command.text(atPath: "\(scene.root)/record.json"))
            try Fleet.Application.Compose.write(record.replacing(#""functions": ["#, with: #""functions": [\#(inner.joined(separator: ", ")), "#), at: "\(scene.root)/record.json")
            let (lines, said) = try await Self.run(.init(json: json), in: scene, exits: 0)
            #expect(said.contains("rule codes break: CKit is not measured: Sources/CKit holds no Swift file\nrule codes break: Kit Macro is not measured: the tests are built without its code\n"))
            #expect(!said.contains("Names") && !said.contains("Support"))
            if json {
                #expect(lines.contains { $0.contains(#""list":"unnoticed""#) && $0.contains(#""file":"Sources/Inner/Inner.swift","line":1"#) }, "\(lines)")
                #expect(lines.contains { $0.contains(#""list":"unrun""#) && $0.contains(#""file":"Sources/Inner/Inner.swift","line":2"#) })
                #expect(lines.count { $0.contains(#""targets not measured":["CKit","Kit Macro"]"#) } == 2)
            } else {
                #expect(lines.contains { $0.hasPrefix("unnoticed\tSources/Inner/Inner.swift:1\t") }, "\(lines)")
                #expect(lines.contains { $0.hasPrefix("unrun\tSources/Inner/Inner.swift:2:21-2:26\t") })
                #expect(lines.contains("not measured, and in none of these numbers: CKit, Kit Macro"))
                #expect(lines.contains { $0.hasPrefix("unnoticed\tSources/Kit/Kit.swift:2\t") } && lines.contains { $0.hasPrefix("unrun\tSources/Kit/Kit.swift:4:") })
            }
        }

        @Test
        func `a package of which no code could be measured says so, and gives no numbers`() async throws {
            let scene = try await Self.scene(runner: "exit 0", ["dump-package": Self.dump([("Kit Macro", "macro"), ("Kit Tests", "test")])])
            defer { scene.remove() }
            try scene.write(["Sources/Kit Macro/Macro.swift": "func expanded() -> Int { 1 }\n"])
            let (lines, said) = try await Self.run(.init(json: true), in: scene, exits: 2)
            #expect(said == "rule codes break: UNMEASURED: no code of the package was measured: Kit Macro (the tests are built without its code)\n")
            #expect(lines == [#"{"state":"unmeasured","reason":"UNMEASURED: no code of the package was measured: Kit Macro (the tests are built without its code)"}"#])
        }

        @Test(arguments: [false, true])
        func `changed lines that hold nothing to break are said to`(json: Swift.Bool) async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            try await scene.commit()
            try scene.write(["Sources/Kit/Plain.swift": "public struct Plain { var size: Int }\n"])
            let (lines, _) = try await Self.run(.init(json: json, since: "HEAD"), in: scene, exits: 0)
            if json {
                #expect(lines.last?.contains(#""changed with nothing to break":["Sources/Kit/Plain.swift"]"#) == true, "\(lines)")
            } else {
                #expect(lines == ["nothing was broken, since the changed lines of Sources/Kit/Plain.swift hold nothing to break that a test runs"])
            }
        }

        @Test
        func `only the unrun code is listed where asked, without breaking anything`() async throws {
            let scene = try await Self.scene(runner: "exit 1")
            defer { scene.remove() }
            let (lines, _) = try await Self.run(.init(unrun: true), in: scene, exits: 0)
            #expect(lines.first?.hasPrefix("unrun\tSources/Kit/Kit.swift:4:38-4:43\t") == true)
            #expect(lines.last == "reasons that count: 0; that do not: 0")
            let closing = try JSON.parse(try #require(try await Self.run(.init(unrun: true, json: true), in: scene, exits: 0).lines.last))
            #expect(Swift.Int(closing["places"]) == 1 && Swift.Int(closing["places per list"]["unrun"]) == 1)
            #expect(!scene.calls.contains { $0.hasPrefix("build ") && !$0.contains("--enable-code-coverage") && !$0.contains("--show-bin-path") })
        }

        @Test
        func `since a commit only the changed lines are broken, and a push reads one line for each gap`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            try scene.write(["Sources/Kit/Kit.swift": Self.source.replacing("width > 20", with: "width > 30")])
            try await scene.commit()
            try scene.write(["Sources/Kit/Kit.swift": Self.source])
            let (lines, said) = try await Self.run(.init(since: "HEAD"), in: scene, exits: 0)
            #expect(lines == ["Sources/Kit/Kit.swift:3: `width > 20` returned false", "1 change on changed lines that no test notices"])
            #expect(said.contains("0 of 3 stretches never ran"))
            #expect(!said.contains("unrun\t"))
        }

        @Test
        func `a target alone is broken in a copy that holds it and its tests, and a reason elsewhere is not judged`() async throws {
            func target(_ name: Swift.String, _ type: Swift.String, _ lower: Swift.String = "") -> Swift.String {
                #"{"name": "\#(name)", "type": "\#(type)", "dependencies": [\#(lower)], "exclude": [], "settings": []}"#
            }
            let targets = [
                target("Kit", "regular"), target("Large", "regular", #"{"byName": ["Kit", null]}"#), target("Kit Tests", "test", #"{"byName": ["Kit", null]}"#),
                target("Large Tests", "test", #"{"byName": ["Large", null]}"#),
            ]
            let dump = #"{"name": "kit", "toolsVersion": {"_version": "6.4.0"}, "dependencies": [], "products": [], "targets": [\#(targets.joined(separator: ", "))]}"#
            let scene = try await Self.scene(
                runner: "exit 0",
                [
                    "dump-package": "cat \"$root/dump.json\"",
                    "test": """
                    sed "s#/kit/Sources#/kit/.build/break/kit/Sources#g" "$root/record.json" > "$root/coverage.json"
                    mkdir -p "${LLVM_PROFILE_FILE%/*}"; : > "$LLVM_PROFILE_FILE"
                    pwd >> "$root/places"
                    """,
                ]
            )
            defer { scene.remove() }
            try Fleet.Application.Compose.write(dump, at: "\(scene.root)/dump.json")
            try scene.write([
                "Sources/Large/Large.swift": "public func large(_ a: Int) -> Bool { a > 1 }\n",
                "Tests/Fixtures/Reasons.json": #"[{"place": "Sources/Large/Large.swift large", "digest": "0000000000000000", "claim": "unnoticeable", "reason": "none", "writer": 1}]"#,
            ])
            for configuration in ["Release", "Debug"] {
                let old = ".build/break/kit/.build/out/Products/\(configuration)/Large Tests-test-runner"
                try Script.install("#!/bin/bash\n[ -z \"$TEST_MUTATION\" ]\n", at: "\(scene.checkout)/\(old)")
            }
            let (lines, said) = try await Self.run(.init(targets: ["Kit"]), in: scene, exits: 0)
            #expect(said.contains("rule codes break: only Kit, with the tests of Kit Tests\n"))
            #expect(lines.contains { $0.hasPrefix("unrun\tSources/Kit/Kit.swift:4:38-4:43\t") }, "\(lines)")
            #expect(lines.count { $0.hasPrefix("unnoticed\tSources/Kit/Kit.swift:") } == 2)
            #expect(!lines.contains { $0.contains("Sources/Large") })
            let copy = "\(scene.checkout)/.build/break/kit"
            #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/places") == "\(copy)\n")
            #expect(Fleet.CI.Command.text(atPath: "\(copy)/Package.swift")?.contains(#"package.targets.removeAll { !(["Kit", "Kit Tests"] as Set<String>).contains($0.name) }"#) == true)
            #expect(try await Self.run(.init(targets: ["Gone"]), in: scene, exits: 2).said.contains("the package has no target Gone whose code can be broken"))
        }

        static func target(_ name: Swift.String, _ type: Swift.String, on lower: [Swift.String] = []) -> Swift.String {
            let dependencies = lower.map { #"{"byName": ["\#($0)", null]}"# }.joined(separator: ", ")
            return #"{"name": "\#(name)", "type": "\#(type)", "dependencies": [\#(dependencies)], "exclude": [], "settings": []}"#
        }

        static func manifest(_ targets: [Swift.String], products: Swift.String = "") -> Swift.String {
            #"{"name": "kit", "toolsVersion": {"_version": "6.4.0"}, "dependencies": [], "products": [\#(products)], "targets": [\#(targets.joined(separator: ", "))]}"#
        }

        @Test
        func `a target without a Swift file is not measured`() async throws {
            let dump = Self.manifest([Self.target("CKit", "regular"), Self.target("CKit Tests", "test", on: ["CKit"])])
            let scene = try await Self.scene(runner: "exit 0", ["dump-package": "cat \"$root/dump.json\""])
            defer { scene.remove() }
            try Fleet.Application.Compose.write(dump, at: "\(scene.root)/dump.json")
            try scene.write(["Sources/CKit/kit.c": "int kit(void) { return 0; }\n"])
            let said = try await Self.run(.init(targets: ["CKit"]), in: scene, exits: 2).said
            #expect(said.contains("CKit has no Swift file"), "\(said)")
        }

        @Test
        func `a manifest that cannot be read is named when the package is cut to a target`() async throws {
            let scene = try await Self.scene(runner: "exit 0", ["dump-package": "echo 'error: no manifest' >&2; exit 1"])
            defer { scene.remove() }
            let said = try await Self.run(.init(targets: ["Kit"]), in: scene, exits: 2).said
            #expect(said.contains("SwiftPM cannot read the manifest of \(scene.checkout)"), "\(said)")
        }

        @Test
        func `a target tested only by the nested test package is broken in a copy whose test package is cut too`() async throws {
            let products = #"{"name": "Large", "settings": [], "targets": ["Large"], "type": {"library": ["automatic"]}}"#
            let root = Self.manifest([Self.target("Kit", "regular"), Self.target("Large", "regular")], products: products)
            let nested = Self.manifest([Self.target("Large Tests", "test", on: ["Elsewhere", "Large"]), Self.target("Other Tests", "test")])
            let scene = try await Self.scene(runner: "exit 0", ["dump-package": "case \"$* $PWD\" in *kit/Tests*) cat \"$root/nested.json\" ;; *) cat \"$root/dump.json\" ;; esac"])
            defer { scene.remove() }
            try Fleet.Application.Compose.write(root, at: "\(scene.root)/dump.json")
            try Fleet.Application.Compose.write(nested, at: "\(scene.root)/nested.json")
            try scene.write(["Sources/Large/Large.swift": "public func large(_ a: Int) -> Bool { a > 1 }\n", "Tests/Package.swift": "// nested\n"])
            let ended = await #expect(processExitsWith: .success, observing: [\.standardErrorContent]) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    let whole = try await Trial(root: scene.checkout, build: "\(scene.checkout)/.build", bodies: false)
                    let trial = try await whole.narrowed(to: ["Large"])
                    try await trial.prepare("\(scene.root)/copy")
                }
            }
            let said = Swift.String(decoding: try #require(ended).standardErrorContent, as: Swift.UTF8.self)
            #expect(said.contains("rule codes break: only Large, with the tests of Large Tests\n"), "\(said)")
            let tests = try #require(Fleet.CI.Command.text(atPath: "\(scene.root)/copy/Tests/Package.swift"))
            #expect(tests.hasPrefix("// nested\n"))
            #expect(tests.contains(#"package.targets.removeAll { !(["Large Tests"] as Set<String>).contains($0.name) }"#), "\(tests)")
        }

        @Test
        func `what keeps the package from being measured is said on standard error`() async throws {
            for (runner, scripts, since, reason) in [
                (
                    "exit 0", ["test": "echo 'error: a test fails'; exit 1"], "",
                    "the tests fail before anything is broken:\nerror: a test fails"
                ),
                (
                    "exit 0", ["test": "echo '[5 / 9] Kit'; kill -KILL $$"], "",
                    "the build was killed by signal 9 (SIGKILL), which Linux sends when no memory is left, before anything is broken:\n[5 / 9] Kit"
                ),
                ("exit 0", ["build": "kill -KILL $$"], "", "the build was killed by signal 9 (SIGKILL), which Linux sends when no memory is left, in the release copy"),
                ("exit 0", ["test": "exit 0"], "", "the tests gave no coverage record"),
                ("exit 0", ["build": "echo 'error: no space left'; exit 1"], "", "the broken copy does not build, and no break is the cause:\nerror: no space left"),
                ("exit 0", ["build": "exit 0"], "", "the build wrote no test runner; breaks are tried on Linux"),
                ("exit 1", [:], "", "fails with every break switched off, and names no test"),
                ("case \"$*\" in *--event-stream*) exit 0 ;; esac; exit 1", [:], "", "the tests fail in the release copy with every break switched off"),
                ("[ -z \"$TEST_MUTATION\" ] || rm -f times-*", [:], "", "bash gave no processor time for "),
                ("exit 0", [:], "absent", "cannot compare the checkout with absent: "),
            ] as [(Swift.String, [Swift.String: Swift.String], Swift.String, Swift.String)] {
                let scene = try await Self.scene(runner: runner, scripts)
                defer { scene.remove() }
                try await scene.commit()
                let said = try await Self.run(.init(since: since), in: scene, exits: 2).said
                #expect(said.hasPrefix("rule codes break: "))
                #expect(said.contains(reason), "\(said)")
            }
        }

        @Test
        func `a break the compiler refuses is dropped, and the build goes on without it`() async throws {
            let scene = try await Self.scene(
                runner: "exit 0",
                [
                    "build-1": """
                    while [ "$1" != --package-path ]; do shift; done
                    grep -o '__testMutation([0-9]*' "$2/Sources/Kit/Kit.swift" | sort -u | wc -l >> "$root/written"
                    echo "${2%/.}/Sources/Kit/Kit.swift:2:60: error: no such operator"
                    exit 1
                    """
                ]
            )
            defer { scene.remove() }
            let (lines, _) = try await Self.run(.init(json: true), in: scene, exits: 0)
            #expect(lines.contains { $0.contains(#""list":"refused""#) && $0.contains(#""line":2,"#) }, "\(lines)")
            #expect(lines.last?.hasPrefix(#"{"breaks":2,"refused":1,"tried":1,"noticed":0,"stopped":0,"unnoticed":1,"reasoned":0,"builds":2,"#) == true)
            #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/written")?.split(separator: "\n") == ["2", "1", "1"])
        }

        @Test
        func `a break that only a debug build notices is counted as noticed`() async throws {
            let scene = try await Self.scene(runner: #"case $0 in *Release*) [ "$TEST_MUTATION" != 1 ] ;; *) [ "$TEST_MUTATION" != 0 ] ;; esac"#)
            defer { scene.remove() }
            let last = try #require(try await Self.run(.init(json: true), in: scene, exits: 0).lines.last)
            #expect(last.hasPrefix(#"{"breaks":2,"refused":0,"tried":2,"noticed":2,"stopped":0,"unnoticed":0,"reasoned":0,"builds":1,"#), "\(last)")
            #expect(last.contains(#""noticed in debug":1,"debug builds":1,"#))
            #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/written")?.split(separator: "\n") == ["2", "2"])
        }

        @Test
        func `the breaks of a declaration that does not build are left out, and the others are measured`() async throws {
            let scene = try await Self.scene(
                runner: "exit 0",
                [
                    "build-1": """
                    while [ "$1" != --package-path ]; do shift; done
                    echo "${2%/.}/Sources/Kit/Kit.swift:2:1: error: the compiler is unable to type-check this expression in reasonable time"
                    exit 1
                    """
                ]
            )
            defer { scene.remove() }
            let lines = try await Self.run(.init(json: true), in: scene, exits: 0).lines
            #expect(lines.count { $0.contains(#""list":"not measured""#) && $0.contains(#""line":2,"#) } == 1, "\(lines)")
            #expect(lines.last?.hasPrefix(#"{"breaks":2,"refused":0,"tried":1,"noticed":0,"stopped":0,"unnoticed":1,"#) == true)
            #expect(Swift.Int(try JSON.parse(try #require(lines.last))["not measured"]) == 1)
        }

        @Test
        func `the number of breaks that no build could measure is said`() async throws {
            let scene = try await Self.scene(
                runner: "exit 0",
                [
                    "build-1": """
                    while [ "$1" != --package-path ]; do shift; done
                    echo "${2%/.}/Sources/Kit/Kit.swift:2:1: error: the compiler is unable to type-check this expression in reasonable time"
                    exit 1
                    """
                ]
            )
            defer { scene.remove() }
            let lines = try await Self.run(.init(), in: scene, exits: 0).lines
            #expect(lines.contains("1 more were not measured: their declaration does not build with them, and no single one is the cause"), "\(lines)")
        }

        @Test
        func `tests that a debug build cannot run are found before the first break is tried`() async throws {
            let scene = try await Self.scene(runner: #"[ -z "$TEST_MUTATION" ] || : > "${0%/.build/*}/.build/tried"; case $0 in *Debug*) kill -KILL $$ ;; esac"#)
            defer { scene.remove() }
            let (lines, said) = try await Self.run(.init(json: true), in: scene, exits: 2)
            #expect(said.contains("the tests of ") && said.contains("in the debug copy, where they run one after another"), "\(said)")
            #expect(Fleet.CI.Command.text(atPath: "\(scene.checkout)/.build/break/kit/.build/tried") == nil)
            let last = try JSON.parse(try #require(lines.last))
            #expect(Swift.String(last["state"] as JSON?) == "unmeasured")
            #expect(Swift.String(last["reason"] as JSON?)?.contains("in the debug copy") == true)
        }

        @Test(arguments: [false, true])
        func `a failure of the debug build keeps what the release build found`(json: Swift.Bool) async throws {
            let failing = #"case $0 in *Debug*) case "$*" in *--event-stream*) exit 1 ;; esac ;; esac; [ "$TEST_MUTATION" != 0 ]"#
            let scene = try await Self.scene(runner: failing)
            defer { scene.remove() }
            let (lines, said) = try await Self.run(.init(json: json), in: scene, exits: 2)
            #expect(said.contains("fails with every break switched off, and names no test"), "\(said)")
            let kept = json ? #""list":"not tried in debug""# : "not tried in debug\tSources/Kit/Kit.swift:3\t"
            #expect(lines.count { $0.contains(kept) } == 1, "\(lines)")
            #expect(!lines.contains { $0.hasPrefix("unnoticed\t") || $0.contains(#""list":"unnoticed""#) })
        }

        @Test
        func `an unnoticed break is a line of text with its place`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            let lines = try await Self.run(.init(), in: scene, exits: 0).lines
            #expect(lines.count { $0.hasPrefix("unnoticed\tSources/Kit/Kit.swift:") && $0.hasSuffix("\tno reason") } == 2, "\(lines)")
        }

        @Test
        func `the package's tests are read, and not those of a package built below them`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            try scene.write(["Tests/.build/checkouts/B.swift": "import Other\n"])
            #expect(try await Trial(root: scene.checkout, build: "", bodies: false).tests == ["import Kit\n"])
        }

        @Test
        func `a test that fails each time with nothing broken ends the measurement by its name`() async throws {
            let scene = try await Self.scene(runner: Self.failing(["broken()"], where: "true") + "\nexit 1")
            defer { scene.remove() }
            let said = try await Self.run(.init(), in: scene, exits: 2).said
            #expect(said.contains("the test broken() fails in the release copy with every break switched off"), "\(said)")
        }

        @Test
        func `of two tests that fail with nothing broken, the first by its name ends the measurement`() async throws {
            let scene = try await Self.scene(runner: Self.failing(["second()", "first()"], where: "true") + "\nexit 1")
            defer { scene.remove() }
            let said = try await Self.run(.init(), in: scene, exits: 2).said
            #expect(said.contains("the test first() fails in the release copy with every break switched off"), "\(said)")
        }

        @Test
        func `the tests that fail only with the switches of the breaks are named in the order of their names`() async throws {
            let scene = try await Self.scene(runner: Self.failing(["second()", "first()"], where: "[[ $0 != *kit.plain* ]]") + "\nexit 0")
            defer { scene.remove() }
            let lines = try await Self.run(.init(), in: scene, exits: 0).lines
            #expect(
                lines.filter { $0.hasPrefix("test of the plain build\t") && $0.contains(" release build ") }.map { $0.split(separator: "\t")[1] }
                    == ["first()", "second()"],
                "\(lines)"
            )
        }

        @Test(arguments: [
            ("echo 'error: not without them'; exit 1", "the package without the breaks does not build in release:\nerror: not without them"),
            (
                #"folder="$2/.build/out/Products/${configuration^}"; mkdir -p "$folder"; cp "$root/runner" "$folder/Other Tests-test-runner"; exit 0"#,
                "the build without the breaks wrote no test runner Kit Tests-test-runner"
            ),
        ])
        func `a build without the switches that gives no runner ends the measurement`(plain: Swift.String, reason: Swift.String) async throws {
            let build = """
                while [ "$1" != --package-path ]; do [ "$1" = -c ] && configuration=$2; shift; done
                case "$2" in *kit.plain*) \(plain) ;; esac
                folder="$2/.build/out/Products/${configuration^}"
                mkdir -p "$folder"; cp "$root/runner" "$folder/Kit Tests-test-runner"; chmod +x "$folder/Kit Tests-test-runner"
                """
            let scene = try await Self.scene(runner: Self.failing(["broken()"], where: "true") + "\nexit 1", ["build": build])
            defer { scene.remove() }
            let said = try await Self.run(.init(), in: scene, exits: 2).said
            #expect(said.contains(reason), "\(said)")
        }

        @Test(arguments: [false, true])
        func `a test that fails only with the switches of the breaks is named and left out, and the breaks are tried`(json: Swift.Bool) async throws {
            let scene = try await Self.scene(
                runner: Self.failing(["fast()"], where: "[[ $0 != *kit.plain* ]]") + "\ncase \"$*\" in *fast*) [ \"$TEST_MUTATION\" != 0 ] ;; *) [[ $0 == *kit.plain* ]] ;; esac"
            )
            defer { scene.remove() }
            let lines = try await Self.run(.init(json: json), in: scene, exits: 0).lines
            let line =
                json
                ? #"{"state":"test of the plain build","test":"Kit_Tests.fast()/A.swift:1:1","build":"release"}"#
                : "test of the plain build\tfast()\tpasses in the release build of the package and fails with the switches of the breaks in it; it was left out"
            #expect(lines.contains(line), "\(lines)")
            #expect(lines.last?.hasPrefix(json ? #"{"breaks":2,"refused":0,"tried":2,"noticed":1,"# : "2 breaks: 0 refused by the compiler, 1 noticed, ") == true, "\(lines)")
            let plain = "\(scene.checkout)/.build/break/kit.plain"
            #expect(Fleet.CI.Command.text(atPath: "\(plain)/Sources/Kit/Kit.swift") == Self.source)
            #expect(Fleet.CI.Command.text(atPath: "\(plain)/Sources/Kit/\(Test::Test.Mutation.Switch.file)") == nil)
        }

        @Test
        func `in JSON a reason stands beside the gap it covers`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            let gaps = try await Self.run(.init(json: true), in: scene, exits: 0).lines.compactMap { line -> Swift.String? in
                let gap = try JSON.parse(line)
                guard let place = Swift.String(gap["place"] as JSON?), let digest = Swift.String(gap["digest"] as JSON?), let kind = Swift.String(gap["kind"] as JSON?) else { return nil }
                return #"{"place": "\#(place)", "digest": "\#(digest)", "claim": "\#(kind == "unrun" ? "unreachable" : "unnoticeable")", "reason": "none comes", "writer": 1}"#
            }
            #expect(gaps.count == 3)
            let changed = #"{"place": "gone", "digest": "ab", "claim": "unnoticeable", "reason": "old", "writer": 1}"#
            try scene.write(["Tests/Fixtures/Reasons.json": "[\((gaps + [changed]).joined(separator: ", "))]"])
            let lines = try await Self.run(.init(json: true, build: "\(scene.root)/elsewhere"), in: scene, exits: 0).lines
            #expect(lines.count { $0.contains(#""list":"reasoned""#) && $0.contains(#""kind":"unrun""#) } == 1, "\(lines)")
            #expect(lines.count { $0.contains(#""list":"reasoned""#) && $0.hasSuffix(#""reason":"none comes"}"#) } == 2)
            let refused = try #require(lines.map { try JSON.parse($0) }.first { Swift.String($0["state"] as JSON?) == "reason that does not count" })
            #expect(["place", "cause"].map { Swift.String(refused[$0]) } == ["gone", "its code changed or is gone"])
            let closing = try JSON.parse(try #require(lines.last))
            #expect(["places", "reasons that count", "reasons that do not count"].map { Swift.Int(closing[$0]) } == [3, 3, 1])
            #expect(try Fleet.Application.Sweep.Graph.entries(of: "\(scene.root)/elsewhere").contains("break"))
        }

        @Test
        func `in JSON a reason of a break that a test notices keeps its place in the list`() async throws {
            let scene = try await Self.scene(runner: #"[ -z "$TEST_MUTATION" ]"#)
            defer { scene.remove() }
            let breaks = Test::Test.Mutation.Source(Self.source, file: "Sources/Kit/Kit.swift").mutations
            let long = try #require(breaks.first { $0.change == "`length > 10` returned false" }?.identity)
            try scene.write([
                "Tests/Fixtures/Reasons.json": #"[{"place": "\#(long.name)", "digest": "\#(long.digest)", "claim": "unnoticeable", "reason": "10 never comes", "writer": 1}]"#
            ])
            let lines = try await Self.run(.init(json: true), in: scene, exits: 0).lines
            let answered = try lines.map { try JSON.parse($0) }.filter { Swift.String($0["list"] as JSON?) == "answered" }
            #expect(answered.map { Swift.String($0["digest"]) } == ["\(long.digest)"], "\(lines)")
        }

        @Test
        func `two unrun places with one digest are both printed and marked shared`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [root = scene.checkout as Swift.String] in
                let trial = try await Trial(root: root, build: "\(root)/.build", bodies: false)
                let source = "func depth() -> Int { 8 }\nfunc depth() -> Int { 8 }\n"
                let file = Path::Path(checking: "Sources/Kit/Twice.swift")!
                let regions = [1, 2].map { line in
                    Test::Test.Coverage.Region(file: file, start: .init(line: line, column: 21), end: .init(line: line, column: 26), count: 0)
                }
                let found = Test::Test.Mutation.Unrun.outermost(regions, in: [file.description: source])
                trial.show((regions, regions, .zero), (found, .init([], at: [])), [], json: true)
            }
            let output = Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self)
            let places = try output.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }.filter { Swift.String($0["state"] as JSON?) == "place" }
            #expect(places.map { Swift.Bool($0["shared"]) } == [true, true], "\(output)")
            #expect(Swift.Set(places.map { Swift.String($0["digest"]) }).count == 1)
        }

        @Test
        func `a test that failed in one of the rounds is left out of the runs of the breaks, and so named`() async throws {
            let scene = try await Self.scene(
                runner: Self.failing(["maybe()", "again()"], where: #"[ "${events##*-}" = 3 ]"#)
                    + "\ncase \"$*\" in *maybe*again* | *again*maybe*) [ \"$TEST_MUTATION\" = 1 ] && exit 137 ;; esac\nexit 0"
            )
            defer { scene.remove() }
            let lines = try await Self.run(.init(exported: true), in: scene, exits: 0).lines
            #expect(
                lines.filter { $0.hasPrefix("unsteady test\t") }.map { $0.split(separator: "\t")[1...].joined(separator: " ") }
                    == ["release", "debug"].flatMap { build in
                        ["again()", "maybe()"].map { "\($0) fails now and then in the \(build) build with nothing broken; it was left out" }
                    },
                "\(lines)"
            )
            #expect(lines.last?.hasPrefix("2 breaks: 0 refused by the compiler, 0 noticed, 1 stopped by a limit, 1 unnoticed, ") == true, "\(lines)")
            #expect(try Self.left(in: "\(scene.checkout)/.build/break/kit").isEmpty)
        }

        static func failing(_ tests: [Swift.String], where condition: Swift.String) -> Swift.String {
            let records = tests.flatMap { test in
                [
                    #"{"version":0,"kind":"test","payload":{"kind":"function","name":"\#(test)","id":"Kit_Tests.\#(test)/A.swift:1:1","isParameterized":false}}"#,
                    #"{"version":0,"kind":"event","payload":{"kind":"issueRecorded","instant":{"absolute":1,"since1970":1},"issue":{"isKnown":false},"messages":[],"testID":"Kit_Tests.\#(test)/A.swift:1:1"}}"#,
                ]
            }
            return """
                all="$*"; events=
                while [ $# -gt 0 ]; do [ "$1" = --event-stream-output-path ] && events=$2; shift; done
                if [ -n "$events" ] && \(condition); then printf '%s\\n' \(records.map { "'\($0)'" }.joined(separator: " ")) > "$events"; exit 1; fi
                set -- $all
                """
        }

        @Test
        func `a runner that is slow with nothing broken is announced before its rounds`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            try await scene.stand(in: "runner", "#!/bin/bash\n")
            try scene.answer(["dump-package": Self.dump([("Kit", "regular")])])
            let ended = await #expect(processExitsWith: .success, observing: [\.standardErrorContent]) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    try Fleet.Application.Compose.make("\(scene.checkout)/.build")
                    let trial = try await Trial(root: scene.checkout, build: "\(scene.checkout)/.build", bodies: false)
                    let limited = try await trial.limited([("\(scene.root)/bin/runner", scene.checkout, [], 900, false)], in: "\(scene.checkout)/.build", .release)
                    let steady = try await trial.steady(limited, in: "\(scene.checkout)/.build", .release).runners
                    #expect(steady.map(\.seconds) == [900] && steady[0].skipped.isEmpty && steady[0].capped)
                }
            }
            let said = Swift.String(decoding: try #require(ended).standardErrorContent, as: Swift.UTF8.self)
            #expect(said.contains("rule codes break: one run of runner takes about 300 seconds in the release copy; 24 runs with nothing broken"))
        }

        @Test
        func `a file belongs to the innermost library that holds it, and one outside all to none`() {
            let trial = Trial(
                root: "/kit",
                build: "",
                bodies: false,
                manifest: "",
                sources: ["Sources/Kit/A.swift": "func a() { b() }", "Sources/Kit/Inner/B.swift": "func b() { a() }", "Other/C.swift": "func c() { a() }"],
                tests: [],
                libraries: [("Kit", "/kit/Sources/Kit"), ("Inner", "/kit/Sources/Kit/Inner")]
            )
            #expect(["Sources/Kit/A.swift", "Sources/Kit/Inner/B.swift", "Other/C.swift"].map(trial.module(of:)) == ["Kit", "Inner", ""])
            #expect(trial.read().map(\.file.description) == ["Other/C.swift", "Sources/Kit/A.swift", "Sources/Kit/Inner/B.swift"])
        }

        @Test
        func `the options are read by their names`() throws {
            let command = try Command.parse(
                Fleet.Application.Break.self,
                from: ["--build", "b", "--bodies", "--unrun", "--since", "c", "--public", "--reasons", "r", "--json", "--target", "A", "--target", "B"],
                initial: .init()
            )
            #expect(command.bodies && command.unrun && command.exported && command.json)
            #expect(command.targets == ["A", "B"])
            #expect([command.build, command.since, command.reasons] == ["b", "c", "r"])
            #expect(Fleet.Application.Break.configuration.name == "break")
        }

        @Test
        func `a program ended by a signal has the code a shell gives it, and one without a file of times says so`() async throws {
            let times = "/tmp/rule-break-times-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(times) }
            let ended = try await Fleet.Application.Break.Timed.run(["true"], script: #"echo '0.002 0.003' > "$1"; kill -KILL $$"#, times: times)
            #expect(ended.code == 137)
            #expect(ended.processor.milliseconds == 5)
            Fleet.Application.Sweep.remove(times)
            let error = await #expect(throws: Fleet::Fleet.Error.self) { try await Fleet.Application.Break.Timed.run(["true"], script: "exit 0", times: times) }
            #expect(error.map { "\($0)" }?.contains("bash ended with exit status 0; ") == true)
            #expect(error.map { "\($0)" }?.contains("cannot read \(times): ") == true)
        }

        @Test(.hang, arguments: ["kept", ".build-break", ".", "deep/kept"])
        func `the copy leaves out the build directory, wherever it lies in the package`(build: Swift.String) async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            try scene.write(["\(build)/break/older/large.txt": "large\n", "deep/file.txt": "kept\n", "Sources/kept/A.txt": "kept\n"])
            _ = try await Self.run(.init(build: build), in: scene, exits: 0)
            let copy = "\(scene.checkout)/\(build)/break/kit"
            #expect(Fleet.CI.Command.text(atPath: "\(copy)/deep/file.txt") == "kept\n")
            #expect(Fleet.CI.Command.text(atPath: "\(copy)/Sources/kept/A.txt") == "kept\n")
            #expect(Fleet.CI.Command.text(atPath: "\(copy)/\(build)/break/older/large.txt") == nil)
        }

        @Test
        func `a run starts from a copy that equals the checkout, whatever the last one left in it`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            _ = try await Self.run(.init(), in: scene, exits: 0)
            let copy = "\(scene.checkout)/.build/break/kit"
            try Fleet.Application.Compose.write("no Swift\n", at: "\(copy)/Tests/Kit Tests/A.swift")
            try Fleet.Application.Compose.write("no Swift\n", at: "\(copy)/Tests/Kit Tests/B.swift")
            Fleet.Application.Sweep.remove("\(copy)/Sources/Kit/Plain.swift")
            _ = try await Self.run(.init(), in: scene, exits: 0)
            #expect(Fleet.CI.Command.text(atPath: "\(copy)/Tests/Kit Tests/A.swift") == "import Kit\n")
            #expect(Fleet.CI.Command.text(atPath: "\(copy)/Tests/Kit Tests/B.swift") == nil)
            #expect(Fleet.CI.Command.text(atPath: "\(copy)/Sources/Kit/Plain.swift") == "public struct Plain {}\n")
        }

        @Test
        func `a break that makes a test change the files of the copy decides nothing about another`() async throws {
            let scene = try await Self.scene(
                runner: """
                    file="Tests/Kit Tests/A.swift"
                    [ "$TEST_MUTATION" != 0 ] || { echo damaged > "$file"; exit 1; }
                    [ "$TEST_MUTATION" != 1 ] || for round in {1..30}; do ! grep -q damaged "$file" || break; sleep 0.1; done
                    ! grep -q damaged "$file"
                    """
            )
            defer { scene.remove() }
            let (lines, said) = try await Self.run(.init(), in: scene, exits: 0)
            #expect(lines.last?.hasPrefix("2 breaks: 0 refused by the compiler, 1 noticed, 0 stopped by a limit, 1 unnoticed, ") == true, "\(lines)")
            #expect(said.contains("a break made a test change the files of the release copy"))
            #expect(Fleet.CI.Command.text(atPath: "\(scene.checkout)/.build/break/kit/Tests/Kit Tests/A.swift") == "import Kit\n")
        }

        @Test
        func `a package that cannot be copied is said to be`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            try await scene.stand(in: "tar", "#!/bin/bash\necho 'tar: no space left' >&2\nexit 1\n")
            #expect(try await Self.run(.init(), in: scene, exits: 2).said.contains("/.build/break/kit: tar: no space left"))
        }

        @Test
        func `files that cannot be kept are said to be, with what the shell said`() async throws {
            let file = "/tmp/rule-break-kept-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(file) }
            try Fleet.Application.Compose.write("", at: file)
            let failure = await #expect(throws: Fleet.Error.self) { _ = try await Fleet.Application.Break.Kept("\(file)/copy") }
            #expect("\(try #require(failure))".contains("cannot keep the files of \(file)/copy: "))
        }

        @Test
        func `a test that fails now and then is named, with the build it failed in`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            for (json, line) in [
                (false, "unsteady test\tmaybe()\tfails now and then in the debug build with nothing broken; it was left out"),
                (true, #"{"state":"unsteady test","test":"Kit_Tests.maybe()/A.swift:1:1","build":"debug"}"#),
            ] {
                let ended = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) { [json = json as Swift.Bool, root = scene.checkout as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        let trial = try await Trial(root: root, build: "\(root)/.build", bodies: false)
                        var outcome = Fleet.Application.Break.Outcome()
                        outcome.unsteady = [(.init(id: "Kit_Tests.maybe()/A.swift:1:1", name: "maybe()", place: nil), .debug)]
                        trial.show(outcome, json: json)
                    }
                }
                let output = Swift.String(decoding: try #require(ended).standardOutputContent, as: Swift.UTF8.self)
                #expect(output.split(separator: "\n").first.map(Swift.String.init) == line)
            }
        }

        @Test
        func `the last words of a build are its errors, or its last twenty lines where it names none`() {
            #expect(Trial.tail("a\nx error: b\nc\ny error: d") == "x error: b\ny error: d")
            let lines = (1...25).map { "line \($0)" }
            #expect(Trial.tail(lines.joined(separator: "\n")) == lines.suffix(20).joined(separator: "\n"))
            #expect(Trial.tail(lines.map { "error: \($0)" }.joined(separator: "\n")) == lines.prefix(20).map { "error: \($0)" }.joined(separator: "\n"))
        }

        @Test
        func `new files count as changed, and a file outside a commit's history is refused with git's words`() async throws {
            let scene = try await Self.scene(runner: "exit 0")
            defer { scene.remove() }
            try await scene.commit()
            try scene.write(["Sources/Kit/New.swift": "public let a = 1\n"])
            let trial = try await Trial(root: scene.checkout, build: "\(scene.checkout)/.build", bodies: false)
            let changes = try await trial.changes(since: "HEAD")
            #expect(changes.holds("Sources/Kit/New.swift", 1, through: 1))
            #expect(!changes.holds("Sources/Kit/Kit.swift", 1, through: 5))
        }
    }
#endif
