#if Command
    import Fleet_Command_Test_Support
    import JSON
    import Path
    import Fleet
    import Fleet_Reason
    import Source
    import Source_Identity
    import Source_Trap
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance) struct `Fleet.Application.Traps Tests` {
        @Test func `a file on which the compiler aborts takes no other file of its module with it`() async throws {
            let root = "/tmp/rule traps \(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(root) }
            try Fleet.Application.Compose.make("\(root)/Sources")
            try Fleet.Application.Compose.make("\(root)/.build/traps/trees")
            try Fleet.Application.Compose.write("", at: "\(root)/Package.swift")
            let aborting = """
                protocol Part<Value> {
                    associatedtype Value
                    func value() -> Value
                }

                func values<each V>(_ parts: repeat any Part<each V>) -> (repeat each V) {
                    (repeat (each parts).value())
                }
                """
            let sources = ["a", "b", "c"].map { "\(root)/Sources/\($0).swift" }
            try Fleet.Application.Compose.write("func a() {}\n", at: sources[0])
            try Fleet.Application.Compose.write(aborting, at: sources[1])
            try Fleet.Application.Compose.write("func c() { a() }\n", at: sources[2])
            let list = "\(root)/.build/t.SwiftFileList"
            try Fleet.Application.Compose.write(sources.map { $0.replacing(" ", with: "\\ ") }.joined(separator: "\n"), at: list)
            let invocation = Fleet.Application.Traps.Invocation(
                module: "t",
                program: ["swiftc", "-module-name", "t", "@\(list)", "-dump-ast", "-dump-ast-format", "json"]
            )
            let read = try #require(
                try await Fleet.Application.Traps.module(invocation, root: root, directory: "\(root)/.build/traps")
            )
            #expect(read.module.files.map(\.path.description) == ["Sources/a.swift", "Sources/c.swift"])
            #expect(read.unread == [sources[1]])
        }

        @Test func `a written reason steers the reading only by the claims a trap can have, and each fault keeps its words`() throws {
            let writer = try #require(Fleet::Fleet.Reason.Job(1))
            let reasons = Fleet::Fleet.Reason.Claim.allCases.map { claim in
                Fleet::Fleet.Reason(place: .init(name: claim.spelled, digest: "d"), claim: claim, text: "a", writer: writer)
            }
            let stated = Fleet.Application.Traps.stated(reasons)
            #expect(stated.map(\.place.name) == ["safe", "precondition"])
            #expect(stated.map(\.claim) == [.safe, .precondition])
            #expect(Fleet.Application.Traps.fault(.shared) == .shared)
            #expect(Fleet.Application.Traps.fault(.needless) == .needless)
        }

        typealias Invocation = Fleet.Application.Traps.Invocation

        @Test func `the calls of the compiler are read from the build's log, one for each module`() {
            let call = "    builtin-SwiftDriver -- /opt/swift/swiftc -module-name Kit @/b/Kit.SwiftFileList -c -j4 -jobs -output-file-map /b/map.json -DA"
            let read = Invocation.read("Building\n\(call)\n\(call) again\nbuiltin-SwiftDriver -- swiftc -c a.swift\nbuiltin-SwiftDriver -- swiftc -module-name\nbuiltin-SwiftDriver -- -c\n")
            #expect(read.map(\.module) == ["Kit"])
            #expect(
                read.first?.program == [
                    "/opt/swift/swiftc", "-module-name", "Kit", "@/b/Kit.SwiftFileList", "-jobs", "-DA", "-Xllvm", "-assert-continue", "-dump-ast",
                    "-dump-ast-format", "json",
                ]
            )
        }

        @Test func `a call keeps every word that does not write or speed up the build`() {
            #expect(Invocation.rewritten(["-c", "-index-store-path", "/i", "-j8"]) == nil)
            #expect(Invocation.rewritten([]) == nil)
            #expect(Invocation.rewritten(["swiftc", "-emit-module-path"])?.first == "swiftc")
            #expect(Invocation.rewritten(["swiftc", "-j", "-jx"])?.prefix(3) == ["swiftc", "-j", "-jx"])
        }

        @Test func `words are cut at spaces that no backslash or quote holds`() {
            #expect(Invocation.words(#"  a\ b  c\\d "e f"#) == ["a b", #"c\d"#, "\"e", "f"])
            #expect(Invocation.words("").isEmpty)
            #expect(Invocation.quoted(#"a 'b  c\d'e  f\ g ' '"#) == ["a", #"b  c\de"#, "f g", " "])
            #expect(Invocation.quoted("a ").count == 1)
        }

        @Test func `the documents of an output are its whole syntax trees, whatever stands in their texts`() {
            let first = #"{"_kind":"source_file","a":{"b":"}\"}\\"},"c":[{}]}"#
            let second = #"{"_kind":"source_file"}"#
            #expect(Invocation.documents("noise {}\n\(first)\n\(second) rest") == [first, second])
            #expect(Invocation.documents(#"{"_kind":"source_file","a":{}"#).isEmpty)
            #expect(Invocation.documents("").isEmpty)
        }

        @Test func `a package is the nearest folder with a manifest above a file, and is named for its folder`() throws {
            let root = "/tmp/rule-traps-package-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(root) }
            for folder in ["outer", "outer/Tests"] {
                try Fleet.Application.Compose.make("\(root)/\(folder)")
                try Fleet.Application.Compose.write("", at: "\(root)/\(folder)/Package.swift")
            }
            typealias Package = Fleet.Application.Traps.Package
            #expect(try Package(holding: "\(root)/outer/Sources/A/A.swift")?.root == "\(root)/outer")
            #expect(try Package(holding: "\(root)/outer/Tests/A Tests/A.swift")?.root == "\(root)/outer/Tests")
            let source = "\(root)/outer/Sources/Package/Package.swift"
            try Fleet.Application.Compose.make("\(root)/outer/Sources/Package")
            try Fleet.Application.Compose.write("", at: source)
            #expect(try Package(holding: source, among: [source])?.root == "\(root)/outer")
            #expect(try Package(holding: "\(root)/A.swift") == nil)
            #expect(try Package(holding: "A.swift") == nil)
            #expect(Package(root: "/a/outer").name == "outer")
            #expect(Package(root: "/").name == "/")
        }

        #if os(Linux)
            static let swift = """
                case "$1" in build) cat "$ANSWERS/log"; exit "$(cat "$ANSWERS/code")";; esac
                """

            static let kit = """
                import Low
                public func first(_ a: [Swift.Int]) -> Swift.Int { a[0] }
                public func half(_ a: Swift.Int) -> Swift.Int { Low.divided(a, by: 2) }

                """

            static let low = """
                public func divided(_ a: Swift.Int, by b: Swift.Int) -> Swift.Int { a / b }
                public func gone(_ a: Swift.Int?, _ b: Swift.Int?) -> Swift.Int { a! + b! }

                """

            private static func stage() async throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                let root = stage.root
                try stage.tool("swift", Self.swift)
                try stage.tool("compiler", "exec swiftc \"$@\"")
                try stage.write("[]", to: "none.json")
                try stage.write("0", to: "answers/code")
                var log = "Building for debugging...\nbuiltin-SwiftDriver -- swiftc -module-name Plugin a.swift\n"
                for (package, module, text) in [("kit/.build/traps/checkouts/low", "Low", Self.low), ("kit", "Kit", Self.kit)] {
                    let source = "\(root)/\(package)/Sources/\(module)/\(module).swift"
                    try stage.write("", to: "\(package)/Package.swift")
                    try stage.write(text, to: "\(package)/Sources/\(module)/\(module).swift")
                    try stage.write("\(source)\n", to: "lists/\(module).SwiftFileList")
                    let call = ["compiler", "-module-name", module, "@\(root)/lists/\(module).SwiftFileList", "-parse-as-library", "-I", "\(root)/modules"]
                    log += "    builtin-SwiftDriver -- \(call.joined(separator: " ")) -c -j2\n"
                    let made = try await Fleet.Application.Sweep.Lint.run([
                        "sh", "-c", "mkdir -p '\(root)/modules' && cd '\(root)/modules' && \"$@\"", "sh", "swiftc", "-module-name", module, source, "-parse-as-library",
                        "-I", "\(root)/modules", "-emit-module", "-emit-module-path", "\(root)/modules/\(module).swiftmodule",
                    ])
                    #expect(made.code == 0, "\(made.err)")
                }
                try stage.write(log, to: "answers/log")
                return stage
            }

            private static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                try await stage.run(
                    ["traps"] + (options.contains("--reasons") ? [] : ["--reasons", "\(stage.root)/none.json"]) + options,
                    exit: code,
                    in: "kit",
                    environment: ["ANSWERS": "\(stage.root)/answers"]
                )
            }

            @Test(.hang)
            func `a place that an argument reaches is a finding, and a call that hands over a safe value is none`() async throws {
                let stage = try await Self.stage()
                try stage.write("{", to: "kit/.build/traps/trees/Kit.json")
                let ended = try await Self.run(stage)
                let lines = ended.out.split(separator: "\n")
                #expect(lines.count == 3)
                #expect(lines.first?.hasPrefix("finding\tindex\tSources/Kit/Kit.swift:2:52\ta[0]\t") == true)
                #expect(lines.first?.hasSuffix("\tno reason") == true)
                #expect(lines.last?.hasPrefix("1 findings in 4 lines, 250 per 1,000; 0 undecided; done: 0 stated, 0 harmless; 0 reasons that count in the packages below; ") == true)
                #expect(try stage.calls.first { $0.hasPrefix("swift build ") } == "swift build --package-path \(stage.root)/kit --scratch-path \(stage.root)/kit/.build/traps --enable-all-traits -v")

                let again = try await Self.run(stage, "--again", "--json")
                #expect(try stage.calls.count { $0.hasPrefix("compiler ") } == 2)
                #expect(try stage.calls.count { $0.hasPrefix("swift build ") } == 1)
                let objects = again.out.split(separator: "\n")
                let place = try JSON.parse(Swift.String(try #require(objects.first)))
                #expect(["state", "check", "list", "kind", "file", "code"].map { Swift.String(place[$0]) } == ["place", "traps", "finding", "index", "Sources/Kit/Kit.swift", "a[0]"])
                #expect(["line", "column"].map { Swift.Int(place[$0]) } == [2, 52])
                let closing = try JSON.parse(Swift.String(try #require(objects.last)))
                #expect(["places", "reasons that count", "reasons that do not count"].map { Swift.Int(closing[$0]) } == [1, 0, 0])
                #expect(Swift.Int(closing["places per list"]["finding"]) == 1)
                #expect(
                    objects.last?.hasPrefix(
                        #"{"findings":1,"undecided":0,"stated":0,"harmless":0,"reasons that count in the packages below":0,"lines":4,"findings per 1000 lines":250,"milliseconds":"#
                    ) == true
                )
                #expect(objects.last?.hasSuffix(#","unread":[]}"#) == true)
            }

            @Test(.hang)
            func `a source file named Package.swift is read, and a run that reads no line of the package's own is unmeasured`() async throws {
                let stage = try await Self.stage()
                let made = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/kit", "init", "-q"])
                let added = try await Fleet.Application.Sweep.Lint.run(["git", "-C", "\(stage.root)/kit", "add", "Sources"])
                #expect(made.code == 0 && added.code == 0, "\(made.err)\(added.err)")
                try stage.write(Self.kit, to: "kit/Sources/Kit/Package.swift")
                try stage.write("\(stage.root)/kit/Sources/Kit/Package.swift\n", to: "lists/Kit.SwiftFileList")
                #expect(try await Self.run(stage).out.contains("1 findings in 4 lines"))
                let log = try stage.text("answers/log").split(separator: "\n").filter { !$0.contains("-module-name Kit ") }.joined(separator: "\n")
                try stage.write(log, to: "answers/log")
                Fleet.Application.Sweep.remove("\(stage.root)/kit/.build/traps/calls.log")
                let ended = try await Self.run(stage, exit: 2)
                #expect(ended.out.isEmpty)
                #expect(ended.err.contains("no line of the package's own sources was read"))
            }

            @Test(.hang)
            func `a run that builds reads the code as it is now, not the trees the last run kept`() async throws {
                let stage = try await Self.stage()
                try stage.write("public func same(_ a: Swift.Int) -> Swift.Int { a }\n", to: "kit/Sources/Kit/Kit.swift")
                #expect(try await Self.run(stage).out.contains("0 findings in 2 lines"))
                try stage.write(Self.kit, to: "kit/Sources/Kit/Kit.swift")
                #expect(try await Self.run(stage).out.contains("1 findings in 4 lines"))
            }

            private static func built() throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                func manifest(_ name: Swift.String, _ rest: Swift.String) -> Swift.String {
                    "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"\(name)\", \(rest))\n"
                }
                try stage.write(manifest("low", #"products: [.library(name: "Low", targets: ["Low"])], targets: [.target(name: "Low")]"#), to: "low/Package.swift")
                try stage.write("[]", to: "none.json")
                try stage.write(Self.low, to: "low/Sources/Low/Low.swift")
                try stage.write(
                    manifest(
                        "kit",
                        #"products: [.library(name: "Kit", targets: ["Kit", "Free"])], dependencies: [.package(path: "../low")], "#
                            + #"targets: [.target(name: "Kit", dependencies: [.product(name: "Low", package: "low")]), .target(name: "Free")]"#
                    ),
                    to: "kit/Package.swift"
                )
                try stage.write(Self.kit, to: "kit/Sources/Kit/Kit.swift")
                try stage.write("public func whole(_ a: Swift.Int?) -> Swift.Int { a! }\n", to: "kit/Sources/Kit/Whole.swift")
                try stage.write("public func free(_ a: [Swift.Int]) -> Swift.Int { a[1] }\n", to: "kit/Sources/Free/Free.swift")
                return stage
            }

            private static func places(_ ended: Fleet.Application.Stage.Ended) -> [Swift.Substring] {
                ended.out.split(separator: "\n").map { line in line[..<(line.firstRange(of: "\"milliseconds\"")?.lowerBound ?? line.endIndex)] }
            }

            @Test(
                .hang,
                arguments: [
                    (file: "kit/Sources/Kit/Whole.swift", text: "// moved\npublic func whole(_ a: Swift.Int?) -> Swift.Int { a! + 1 }\n", again: ["Kit"]),
                    (file: "kit/Sources/Kit/Whole.swift", text: "", again: ["Kit"]),
                    (
                        file: "low/Sources/Low/Low.swift", text: "public func divided(_ a: Swift.Int, by b: Swift.Int, _ c: Swift.Int = 0) -> Swift.Int { a / (b - 2) + c }\n",
                        again: ["Kit", "Low"]
                    ),
                ]
            )
            func `after a changed or removed file or a changed dependency the answer is that of a run from nothing, and only what changed is dumped again`(
                file: Swift.String,
                text: Swift.String,
                again: [Swift.String]
            ) async throws {
                let stage = try Self.built()
                let modules = ["Free", "Kit", "Low"]
                let first = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json"], in: "kit")
                #expect(first.out.contains("Sources/Kit/Whole.swift") && first.out.contains("Sources/Free/Free.swift"), "\(first)")
                for module in modules {
                    let tree = "kit/.build/traps/trees/\(module).json"
                    try stage.write("\(try stage.text("\(tree)"))\nkept", to: "\(tree)")
                }
                if text.isEmpty { Fleet.Application.Sweep.remove("\(stage.root)/\(file)") } else { try stage.write(text, to: "\(file)") }
                let later = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json"], in: "kit")
                #expect(try modules.filter { try !stage.text("kit/.build/traps/trees/\($0).json").hasSuffix("\nkept") } == again)
                let nothing = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json", "--build", "\(stage.root)/new"], in: "kit")
                #expect(Self.places(later) == Self.places(nothing))
                #expect(Self.places(later) != Self.places(first))
            }

            @Test(.hang, arguments: ["kit/Sources/Kit/Whole.swift", "low/Sources/Low/Low.swift"])
            func `after another build compiled what changed in the kept folder the answer is that of a run from nothing`(file: Swift.String) async throws {
                let stage = try Self.built()
                let first = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json"], in: "kit")
                try stage.write("// moved\n\(try stage.text("\(file)"))", to: "\(file)")
                let kit = "\(stage.root)/kit"
                let built = try await Fleet.Application.Sweep.Lint.run([
                    "swift", "build", "--package-path", kit, "--scratch-path", "\(kit)/.build/traps", "--enable-all-traits",
                ])
                #expect(built.code == 0, "\(built.err)")
                let later = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json"], in: "kit")
                let nothing = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json", "--build", "\(stage.root)/new"], in: "kit")
                #expect(Self.places(later) == Self.places(nothing))
                if file.hasPrefix("kit/") { #expect(Self.places(later) != Self.places(first)) }
            }

            private static func listed(_ ended: Fleet.Application.Stage.Ended, under folder: Swift.String = "Sources/") -> [Swift.Substring] {
                places(ended).filter { $0.contains("\"file\":\"\(folder)") }
            }

            @Test(.hang)
            func `a run for one target lists exactly the places of that target that a whole run lists`() async throws {
                let stage = try Self.built()
                let whole = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json"], in: "kit")
                for target in ["Kit", "Free"] {
                    let expected = Self.listed(whole, under: "Sources/\(target)/")
                    let alone = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json", "--target", target, "--build", "\(stage.root)/\(target)"], in: "kit")
                    #expect(!expected.isEmpty)
                    #expect(Self.listed(alone) == expected)
                    let other = target == "Kit" ? "Free" : "Kit"
                    #expect(throws: (any Swift.Error).self) { try stage.text("\(target)/traps/trees/\(other).json") }
                    let again = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json", "--again", "--target", target], in: "kit")
                    #expect(Self.listed(again) == expected)
                }
                let both = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--json", "--again", "--target", "Kit", "--target", "Free"], in: "kit")
                #expect(Self.listed(both) == Self.listed(whole))
                let none = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--target", "Low"], exit: 2, in: "kit")
                #expect(none.err.contains("the package has no target Low with code of its own; it has Free, Kit"))
            }

            @Test(.hang)
            func `a place that another target's caller can change is marked, and no other`() async throws {
                let stage = try Self.built()
                try stage.write(
                    "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"kit\", targets: [.target(name: \"Kit\"), .target(name: \"Free\", dependencies: [\"Kit\"])])\n",
                    to: "kit/Package.swift"
                )
                try stage.write(
                    "package func shared(_ a: [Swift.Int], _ i: Swift.Int) -> Swift.Int { a[i] }\npublic func open(_ a: [Swift.Int]) -> Swift.Int { a[0] }\n",
                    to: "kit/Sources/Kit/Kit.swift"
                )
                Fleet.Application.Sweep.remove("\(stage.root)/kit/Sources/Kit/Whole.swift")
                try stage.write("import Kit\npublic func free(_ a: [Swift.Int], _ i: Swift.Int) -> Swift.Int { shared(a, i) }\n", to: "kit/Sources/Free/Free.swift")
                let alone = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--target", "Kit"], in: "kit")
                let marked = alone.out.split(separator: "\n").filter { $0.hasSuffix("\tonly a whole run decides its digest") }
                #expect(marked.count == 1)
                #expect(marked.first?.hasPrefix("undecided\tindex\tSources/Kit/Kit.swift:1:") == true, "\(alone)")
                #expect(alone.out.contains("; 1 places only a whole run decides; "))
                let whole = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json"], in: "kit")
                #expect(whole.out.contains("finding\tindex\tSources/Kit/Kit.swift:1:"), "\(whole)")
                #expect(!whole.out.contains("whole run"))
                let leaf = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json", "--target", "Free"], in: "kit")
                #expect(!leaf.out.contains("whole run"), "\(leaf)")
            }

            @Test(.hang)
            func `a call below that can trap names the place where the trap is written`() async throws {
                let stage = try await Self.stage()
                try stage.write("import Low\npublic func whole(_ a: Swift.Int?) -> Swift.Int { Low.gone(a, 1) }\n", to: "kit/Sources/Kit/Kit.swift")
                let ended = try await Self.run(stage)
                let line = try #require(ended.out.split(separator: "\n").first)
                #expect(line.contains("\tbelow: low Sources/Low/Low.swift:2:"))
                #expect(line.hasSuffix(" more"))
                let json = try await Self.run(stage, "--again", "--json")
                #expect(json.out.contains(#""below":[{"package":"low","file":"Sources/Low/Low.swift","line":2,"column":"#))
            }

            @Test(.hang)
            func `a reason for the exact place counts, one for another does not, and unreadable ones below are named`() async throws {
                let stage = try await Self.stage()
                let first = try await Self.run(stage, "--json")
                let finding = try JSON.parse(Swift.String(try #require(first.out.split(separator: "\n").first)))
                let entry = JSON.object([
                    ("place", finding["place"]), ("digest", finding["digest"]), ("claim", .string("precondition")), ("reason", .string("stated")), ("writer", .number(1)),
                ])
                try stage.write("[\(entry.serialize())]", to: "kit/Tests/Fixtures/Reasons.json")
                try stage.write("{", to: "kit/.build/traps/checkouts/low/Tests/Fixtures/Reasons.json")
                let ended = try await Self.run(stage, "--again")
                #expect(ended.out.hasPrefix("stated\tindex\tSources/Kit/Kit.swift:2:52\ta[0]\t"))
                #expect(ended.out.contains("; 0 undecided; done: 1 stated, "))
                #expect(ended.err.contains("rule codes traps: the reasons of \(stage.root)/kit/.build/traps/checkouts/low are not read: "))
                try stage.write("[]", to: "kit/Tests/Fixtures/Reasons.json")
                #expect(try await Self.run(stage, "--again").out.hasPrefix("finding\t"))
            }

            @Test(.hang)
            func `one answer holds the reasons of the package and of each fleet package below it, and a row is printed for a place without one`() async throws {
                let stage = try await Self.stage()
                try stage.write("import Low\npublic func whole(_ a: Swift.Int?) -> Swift.Int { Low.gone(a, 1) }\n", to: "kit/Sources/Kit/Kit.swift")
                let low = "\(stage.root)/kit/.build/traps/checkouts/low"
                for (folder, origin) in [(low, "https://github.com/rule-codes/low.git"), ("\(stage.root)/kit", "git@github.com:rule-codes/kit.git")] {
                    let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", "git -C \"$1\" init -q && git -C \"$1\" remote add origin \"$2\"", "sh", folder, origin])
                    #expect(made.code == 0, "\(made.err)")
                }
                func answer(_ reasons: [JSON]) throws {
                    let rows = [("rule-codes/kit", []), ("rule-codes/low", reasons)].map { name, reasons in
                        JSON.object([("repository", .string(name)), ("known", .bool(true)), ("reasons", .array(reasons))])
                    }
                    try stage.write(JSON.object([("repositories", .array(rows))]).serialize(), to: "answer.json")
                }
                try stage.tool("curl", "cat > /dev/null; cat '\(stage.root)/answer.json'")
                try answer([])
                let asked = ["--reasons", ""]
                let first = try await Self.run(stage, "--json", asked[0], asked[1])
                let finding = try JSON.parse(Swift.String(try #require(first.out.split(separator: "\n").first)))
                let below = try #require(finding["below"].array)
                let state = try await Self.run(stage, "--again", "--state", "--reasons", "\(stage.root)/none.json", "--repository", "rule-codes/kit")
                let row = try JSON.parse(Swift.String(try #require(state.out.split(separator: "\n").first)))
                #expect(["report", "repository", "verdict"].map { Swift.String(row[$0]) } == ["traps", "rule-codes/kit", "stands"])
                try answer(
                    below.map { cause in
                        JSON.object([("place", cause["place"]), ("digest", cause["digest"]), ("claim", .string("safe")), ("reason", .string("never nil")), ("job", .number(7))])
                    }
                )
                let ended = try await Self.run(stage, "--again", asked[0], asked[1])
                #expect(ended.out.contains("\n0 findings in "), "\(ended)")
                #expect(ended.out.contains("; \(below.count) reasons that count in the packages below; "), "\(ended)")
                #expect(try stage.calls.count { $0.hasPrefix("curl ") } == 3)
            }

            @Test(.hang)
            func `json marks two places with one digest, and counts no reason for them nor for changed code`() async throws {
                let stage = try await Self.stage()
                try stage.write("let a = [1]\n_ = a[7]\n_ = a[7]\npublic func first(_ b: [Swift.Int]) -> Swift.Int { b[0] }\n", to: "kit/Sources/Kit/Kit.swift")
                try stage.write(try stage.text("answers/log").replacing(" -parse-as-library", with: ""), to: "answers/log")
                func objects(_ ended: Fleet.Application.Stage.Ended) throws -> [JSON] {
                    try ended.out.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                }
                func places(_ objects: [JSON]) -> [JSON] { objects.filter { Swift.String($0["state"] as JSON?) == "place" } }
                let bare = places(try objects(try await Self.run(stage, "--json")))
                try #require(bare.count == 3)
                #expect(bare.map { Swift.Bool($0["shared"]) == true }.count { $0 } == 2)
                #expect(Swift.Set(bare.filter { Swift.Bool($0["shared"]) == true }.map { Swift.String($0["digest"]) }).count == 1)
                let rows = bare.map { (Swift.String($0["place"]), Swift.String($0["digest"])) }
                let written =
                    (Swift.Set(rows.map { "\($0.0)\t\($0.1)" }).sorted().map { row in
                        let parts = row.split(separator: "\t")
                        return #"{"place": "\#(parts[0])", "digest": "\#(parts[1])", "claim": "safe", "reason": "r", "writer": 1}"#
                    } + [#"{"place": "\#(rows[0].0)", "digest": "ab", "claim": "safe", "reason": "old", "writer": 1}"#]).joined(separator: ", ")
                try stage.write("[\(written)]", to: "reasons.json")
                let judged = try objects(try await Self.run(stage, "--again", "--json", "--reasons", "\(stage.root)/reasons.json"))
                #expect(places(judged).map { Swift.String($0["list"]) }.count { $0 == "harmless" } == 1, "\(judged)")
                let refused = judged.filter { Swift.String($0["state"] as JSON?) == "reason that does not count" }.map { Swift.String($0["cause"]) }.sorted()
                #expect(refused == ["another place has the same digest", "its code changed or is gone"])
                let closing = try #require(judged.last)
                #expect(["places", "reasons that count", "reasons that do not count"].map { Swift.Int(closing[$0]) } == [3, 1, 2])
            }

            @Test(.hang)
            func `a package that does not build, prints no call or gives no tree is not measured`() async throws {
                let stage = try await Self.stage()
                try stage.write("error: it is broken\n", to: "answers/log")
                try stage.write("1", to: "answers/code")
                let broken = try await Self.run(stage, exit: 2)
                #expect(broken.err.hasPrefix("rule codes traps: "))
                #expect(broken.err.contains("the package does not build:\nerror: it is broken\n"))
                try stage.write("137", to: "answers/code")
                let killed = try await Self.run(stage, exit: 2)
                #expect(killed.err.contains("the build was killed by signal 9 (SIGKILL), which Linux sends when no memory is left:\nerror: it is broken\n"))
                try stage.write("0", to: "answers/code")
                #expect(try await Self.run(stage, exit: 2).err.contains("the build printed no call of the compiler"))
                for (tool, said) in [("true", "the compiler printed no tree of Kit:\n"), ("false", "the compiler named no call of its own for one file of Kit")] {
                    try stage.write("builtin-SwiftDriver -- \(tool) -module-name Kit @\(stage.root)/lists/Kit.SwiftFileList\n", to: "answers/log")
                    #expect(try await Self.run(stage, exit: 2).err.contains(said))
                }
            }

            @Test(.hang)
            func `a place that is not decided is listed so, and a file without a tree is counted`() async throws {
                let stage = try await Self.stage()
                try stage.write(
                    """
                    public func bound(_ a: UnsafeMutableRawPointer) { _ = a.bindMemory(to: Swift.Int.self, capacity: 1) }
                    protocol Part<Value> { associatedtype Value; func value() -> Value }
                    """,
                    to: "kit/Sources/Kit/Kit.swift"
                )
                try stage.write("func values<each V>(_ parts: repeat any Part<each V>) -> (repeat each V) { (repeat (each parts).value()) }\n", to: "kit/Sources/Kit/Aborting.swift")
                try stage.write("\(stage.root)/kit/Sources/Kit/Kit.swift\n\(stage.root)/kit/Sources/Kit/Aborting.swift\n", to: "lists/Kit.SwiftFileList")
                let ended = try await Self.run(stage, "--build", "\(stage.root)/kit/.build")
                #expect(ended.out.hasPrefix("undecided\tunseen\tSources/Kit/Kit.swift:1:"))
                #expect(ended.out.contains("; 1 files not read; "))
                #expect(ended.err.contains("not read, the compiler printed no tree: \(stage.root)/kit/Sources/Kit/Aborting.swift\n"))
                #expect(try await Self.run(stage, "--json").out.hasSuffix(#","unread":["Sources/Kit/Aborting.swift"]}"# + "\n"))
            }

            @Test(.hang)
            func `a build without a module of the package has no line and no finding`() async throws {
                let stage = try await Self.stage()
                let log = try stage.text("answers/log").split(separator: "\n").filter { !$0.contains("-module-name Kit ") }
                try stage.write(log.joined(separator: "\n"), to: "answers/log")
                let ended = try await Self.run(stage)
                #expect(ended.out.contains("\n0 findings in 0 lines, 0 per 1,000; 0 undecided; "))
            }

            @Test(.hang)
            func `what the build wrote itself is no file of a module, and a module outside every package is named for the root`() async throws {
                let stage = try Fleet.Application.Stage()
                let root = stage.root
                try stage.write("func a() {}\n", to: "Sources/a.swift")
                try stage.write("func b() {}\n", to: "build/out/b.swift")
                try stage.write("\(root)/Sources/a.swift\n\(root)/build/out/b.swift\n", to: "a.SwiftFileList")
                try Fleet.Application.Compose.make("\(root)/build/trees")
                let invocation = Invocation(module: "A", program: ["swiftc", "-module-name", "A", "@\(root)/a.SwiftFileList", "-dump-ast", "-dump-ast-format", "json"])
                let read = try #require(try await Fleet.Application.Traps.module(invocation, root: root, directory: "\(root)/build"))
                #expect(read.module.files.map(\.path.description) == ["Sources/a.swift"])
                #expect(read.module.own == false)
                #expect(read.package == nil)
                #expect(read.unread.isEmpty)
            }

            @Test(.hang)
            func `a call for one file that cannot be started, or that the compiler does not name, is refused`() async throws {
                let stage = try Fleet.Application.Stage()
                let silent = await #expect(throws: Fleet.Error.self) {
                    try await Invocation(module: "A", program: ["echo", "nothing"]).alone(["a.swift"], of: ["a.swift"], at: "\(stage.root)/list")
                }
                #expect(silent.map { "\($0)".contains("the compiler named no call of its own for one file of A") } == true)
                let long = Swift.String(repeating: "a", count: 1 << 21)
                let refused = await #expect(throws: Fleet.Error.self) {
                    try await Invocation(module: "A", program: ["echo", "swiftc -frontend -primary-file a.swift"]).alone([long], of: [long], at: "\(stage.root)/list")
                }
                #expect(refused.map { "\($0)".contains("cannot run swiftc -frontend ") } == true)
            }

            @Test(.hang)
            func `a call without a file list and one of a package from outside are left out`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write("\(stage.root)/checkouts/swift-syntax/A.swift\n", to: "a.SwiftFileList")
                try stage.write("", to: "b.SwiftFileList")
                for word in ["a.swift", "@\(stage.root)/a.SwiftFileList", "@\(stage.root)/b.SwiftFileList"] {
                    let invocation = Invocation(module: "A", program: ["false", word])
                    let read = try await Fleet.Application.Traps.module(invocation, root: stage.root, directory: stage.root)
                    #expect(read == nil, "\(word)")
                }
            }
        #endif
    }
#endif

#if Command && !os(Windows)
    extension `Fleet.Application.Traps Tests` {
        typealias Kept = Fleet.Application.Traps.Kept

        private static func lists(_ stage: Fleet.Application.Stage) -> Swift.String {
            let call = "builtin-SwiftDriver -- swiftc -module-name A @\(stage.root)/a.SwiftFileList"
            return "info: Target 'A' in project 'kit' (no dependencies)\n\(call)\n"
        }

        @Test func `a target the build does not hold is named, and a source that is gone counts as an empty one`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write(Self.lists(stage), to: "calls.log")
            try stage.write("\(stage.root)/a.swift\n", to: "a.SwiftFileList")
            let kept = Kept(directory: stage.root)
            let missing = #expect(throws: Fleet.Error.self) { try kept.invocations(of: ["Nope"]) }
            #expect(missing == .unmeasured("no build here holds Nope; run without --again"))
            let gone = try kept.invocations().map(\.stamp)
            try stage.write("", to: "a.swift")
            #expect(try kept.invocations().map(\.stamp) == gone)
            try stage.write("let a = 1\n", to: "a.swift")
            #expect(try kept.invocations().map(\.stamp) != gone)
        }

        private static func printing(_ stage: Fleet.Application.Stage, _ sources: [Swift.String], prints: Swift.String) throws -> Invocation {
            try stage.write(sources.map { $0 + "\n" }.joined(), to: "a.SwiftFileList")
            try Fleet.Application.Compose.make("\(stage.root)/trees")
            let script = "echo \"$@\" > '\(stage.root)/asked'; for file in \(prints); do printf '{\"_kind\":\"source_file\",\"filename\":\"%s\"}\\n' \"$file\"; done"
            return Invocation(module: "A", program: ["sh", "-c", script, "sh", "@\(stage.root)/a.SwiftFileList"])
        }

        @Test func `a tree of each of many files is kept, and more than one job is asked of the compiler by its option`() async throws {
            let stage = try Fleet.Application.Stage()
            let sources = (0..<32).map { "/w/\($0).swift" }
            let many = try Self.printing(stage, sources, prints: sources.joined(separator: " "))
            try await Kept(directory: stage.root).dump([many])
            #expect(try Invocation.documents(stage.text("trees/A.json")).compactMap(Invocation.file) == sources)
            _ = try await Kept(directory: stage.root).dump(many, of: sources, jobs: 4)
            #expect(try stage.text("asked").split(separator: " ").last == "-j4\n")
        }

        @Test func `the trees come in the order of the file list, each file at its first place, and one of no file of it last`() async throws {
            let stage = try Fleet.Application.Stage()
            let sources = ["/w/b.swift", "/w/a.swift", "/w/b.swift"]
            let invocation = try Self.printing(stage, sources, prints: "/w/other.swift /w/a.swift /w/b.swift")
            let dumped = try await Kept(directory: stage.root).dump(invocation, of: sources)
            #expect(dumped.documents.compactMap(Invocation.file) == ["/w/b.swift", "/w/a.swift", "/w/other.swift"])
        }

        @Test(.hang) func `a module's name is its target's with each other character replaced, and a path of its own is taken`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.write(
                """
                // swift-tools-version: 6.2
                import PackageDescription
                let package = Package(name: "kit", targets: [
                    .target(name: "Odd Kit-2", path: "Code"), .target(name: "User", dependencies: ["Odd Kit-2"]),
                    .executableTarget(name: "tool", dependencies: ["Odd Kit-2"]),
                ])
                """,
                to: "Package.swift"
            )
            let part = try await Fleet.Application.Traps.Part(root: stage.root, targets: ["Odd Kit-2", "tool"])
            #expect(part.paths == ["Code", "Sources/tool"])
            #expect(part.exposed == ["Odd_Kit_2"])
        }

        @Test(.hang) func `where the free memory cannot be read there are as many jobs as with all the memory there could be`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.tool("cat", "[ -e \"$TMPDIR/broken\" ] && exit 1; echo 'MemAvailable: 999999999999 kB'")
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(root)
                    let most = try await Fleet.Application.Traps.jobs()
                    try Fleet.Application.Compose.write("", at: "\(root)/broken")
                    #expect(try await Fleet.Application.Traps.jobs() == most)
                }
            }
        }

        @Test func `a C function that only hands its numbers on to math h is total`() throws {
            let stage = try Fleet.Application.Stage()
            try stage.write("#include <math.h>\nstatic inline double hyper(double x) { return acosh(x); }\n", to: "Sources/C/include/one.h")
            #expect(try Fleet.Application.Traps.shims(below: stage.root) == ["c:one.h@F@hyper"])
        }

        #if os(Linux)
            @Test(.hang)
            func `a folder that another package was built in gives the places of a build from nothing`() async throws {
                let stage = try Self.built()
                let top = """
                    // swift-tools-version: 6.4
                    import PackageDescription
                    let package = Package(name: "top", dependencies: [.package(path: "../low")], targets: [.target(name: "Top", dependencies: [.product(name: "Low", package: "low")])])

                    """
                try stage.write("// swift-tools-version: 6.4\nimport PackageDescription\nlet package = Package(name: \"bare\", targets: [.target(name: \"Bare\")])\n", to: "bare/Package.swift")
                try stage.write("public func bare() {}\n", to: "bare/Sources/Bare/Bare.swift")
                try stage.write(top, to: "top/Package.swift")
                try stage.write("import Low\npublic func whole(_ a: Swift.Int?) -> Swift.Int { Low.gone(a, 1) }\n", to: "top/Sources/Top/Top.swift")
                func places(of package: Swift.String, in folder: Swift.String) async throws -> [Swift.String] {
                    let ended = try await stage.run(["traps", "--json", "--build", "\(stage.root)/\(folder)", "--reasons", "\(stage.root)/none.json"], in: try Fleet.Application.Compose.path(package))
                    return ended.out.split(separator: "\n").filter { $0.contains("\"state\":\"place\"") }.map(Swift.String.init)
                }
                let alone = try await places(of: "top", in: "alone")
                #expect(alone.count == 1)
                for package in ["top", "bare", "top"] {
                    let found = try await places(of: package, in: "shared")
                    if package == "top" { #expect(found == alone) }
                }
            }

            @Test(.hang)
            func `the trees of a module that the package no longer has are removed`() async throws {
                let stage = try Self.built()
                _ = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json"], in: "kit")
                #expect(try stage.exists("kit/.build/traps/trees/Free.json"))
                let manifest = try stage.text("kit/Package.swift")
                try stage.write(
                    manifest.replacing(#"["Kit", "Free"]"#, with: #"["Kit"]"#).replacing(#", .target(name: "Free")"#, with: ""),
                    to: "kit/Package.swift"
                )
                Fleet.Application.Sweep.remove("\(stage.root)/kit/Sources/Free")
                _ = try await stage.run(["traps", "--reasons", "\(stage.root)/none.json"], in: "kit")
                #expect(try !stage.exists("kit/.build/traps/trees/Free.json"))
                #expect(try !stage.exists("kit/.build/traps/trees/Free.call"))
                #expect(try stage.exists("kit/.build/traps/trees/Kit.json"))
            }

            @Test(.hang)
            func `a claim that a place is safe lists it as harmless, and JSON says which places only a whole run decides`() async throws {
                let stage = try await Self.stage()
                let first = try await Self.run(stage, "--json")
                let finding = try JSON.parse(Swift.String(try #require(first.out.split(separator: "\n").first)))
                let entry = JSON.object([
                    ("place", finding["place"]), ("digest", finding["digest"]), ("claim", .string("safe")), ("reason", .string("stated")), ("writer", .number(1)),
                ])
                try stage.write("[\(entry.serialize())]", to: "kit/Tests/Fixtures/Reasons.json")
                let ended = try await Self.run(stage, "--again")
                #expect(ended.out.hasPrefix("harmless\tindex\tSources/Kit/Kit.swift:2:52\t"), "\(ended)")
                #expect(ended.out.contains("; done: 0 stated, 1 harmless; "))
                let listed = try await Self.run(stage, "--again", "--json")
                let head = try JSON.parse(Swift.String(try #require(listed.out.split(separator: "\n").first)))
                #expect(["state", "check", "list"].map { Swift.String(head[$0]) } == ["place", "traps", "harmless"], "\(listed)")

                let shared = try Self.built()
                try shared.write(
                    "// swift-tools-version: 6.2\nimport PackageDescription\nlet package = Package(name: \"kit\", targets: [.target(name: \"Kit\"), .target(name: \"Free\", dependencies: [\"Kit\"])])\n",
                    to: "kit/Package.swift"
                )
                try shared.write("package func shared(_ a: [Swift.Int], _ i: Swift.Int) -> Swift.Int { a[i] }\n", to: "kit/Sources/Kit/Kit.swift")
                Fleet.Application.Sweep.remove("\(shared.root)/kit/Sources/Kit/Whole.swift")
                try shared.write("import Kit\npublic func free(_ a: [Swift.Int], _ i: Swift.Int) -> Swift.Int { shared(a, i) }\n", to: "kit/Sources/Free/Free.swift")
                let lines = try await shared.run(["traps", "--reasons", "\(shared.root)/none.json", "--json", "--target", "Kit"], in: "kit").out.split(separator: "\n")
                #expect(lines.filter { $0.hasSuffix(#","only a whole run decides its digest":true}"#) }.count == 1, "\(lines)")
                #expect(lines.last?.hasSuffix(#","only a whole run gives":1}"#) == true, "\(lines)")
            }
        #endif
    }
#endif
