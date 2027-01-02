#if Command && os(Linux)
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang)
    struct `Fleet.Application.Allocations+settle Tests` {
        typealias Scene = Fleet.Application.Allocations.Scene
        typealias Counting = Fleet.Application.Allocations.Counting
        typealias Settled = Fleet.Application.Allocations.Settled
        typealias Refusal = Source::Source.Swift.Plan.Refusal

        static func settled(in scene: Scene) async throws -> (settled: Settled, counting: Counting) {
            try scene.enter()
            let command = Fleet.Application.Allocations(count: true, path: ".", repeats: 0)
            var (source, countings) = try command.gathered()
            let settled = try await command.settled(&countings, source: &source, scratch: ".build/allocations")
            return (settled, try #require(countings.first))
        }

        static func text(_ settled: Settled) -> Swift.String {
            switch settled {
            case .ran: "ran"
            case .part(let left): "part: \(left.joined(separator: ","))"
            case .stopped(let reason): "stopped: \(reason)"
            case .failed(let reasons): "failed: \(reasons.joined(separator: "|"))"
            case .notbuilt(let broken, let reasons): "notbuilt: \(broken.joined(separator: ",")): \(reasons.joined(separator: "|"))"
            }
        }

        static let hand = [
            "Tests/Allocations/Kit/Kit.size.swift": """
            #if !DEBUG
                extension Allocations {
                    @Test
                    func `size by hand`() { Self.record("Kit.size()", expected: 0) { _ = Kit.size() } }
                }
            #endif

            """
        ]

        @Test
        func `a call the compiler refuses is left out with the compiler's message, and the rest is counted`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            let tests = try scene.tests()
            let size = try #require(tests["Kit.size()"])
            let sum = try #require(tests["Kit.sum(_:)"])
            try scene.answer([
                "build-1": Scene.refused(at: "Self.record(\"\(size)\"", "no such call") + "\nexit 1",
                "test": Scene.counted(sum, 2),
            ])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.refused.map(\.declaration) == ["Kit.size()"])
                    #expect(counting.refused.map(\.message) == ["no such call"])
                    #expect(counting.results.map(\.call) == ["Kit.sum(_:)"])
                    #expect(counting.results.map(\.count) == [2])
                    #expect(counting.uncounted.first { $0.declaration == "Kit.size()" }?.reason == Refusal.refused)
                    #expect(scene.calls.count { $0.hasPrefix("build ") } == 2)
                    #expect(scene.calls.contains("package update --package-path .build/allocations"))
                }
            }
        }

        @Test
        func `a value the compiler refuses takes each call built from it out, with the message of the value`() async throws {
            let scene = try await Scene([
                "Sources/Kit/Kit.swift": """
                public struct Token { public init(name: Int) {} }
                public enum Kit {
                    public static func read(_ token: Token, _ values: [Int]) -> Int { 0 }
                    public static func size() -> Int { 0 }
                }

                """
            ])
            defer { scene.remove() }
            try scene.answer(["build-1": Scene.refused(at: "= Token(name:", "no such value") + "\nexit 1"])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.refused.map { "\($0.declaration): \($0.message)" } == ["Kit.read(_:_:): no such value"])
                    #expect(counting.unmeasured.map { "\($0.declaration): \($0.reason)" } == ["Kit.read(_:_:): \(Refusal.refused(growth: "no such value"))"])
                    #expect(counting.plan.calls.map(\.declaration).contains("Kit.size()"))
                }
            }
        }

        @Test
        func `a call whose value is built from a refused one is left out, though the compiler named neither`() async throws {
            let scene = try await Scene([
                "Sources/Kit/Kit.swift": """
                public struct Seed { public init(name: Int) {} }
                public struct Token { public init(seed: Seed) {} }
                public enum Kit { public static func read(_ token: Token) -> Int { 0 } }

                """
            ])
            defer { scene.remove() }
            try scene.answer(["build-1": Scene.refused(at: "= Seed(name:", "no such value") + "\nexit 1"])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.refused.first { $0.declaration == "Kit.read(_:)" }?.message == "a value it is built from was refused", "\(counting.refused)")
                }
            }
        }

        @Test
        func `the instructions of a growth are not counted without a runner, nor read from an earlier run`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    try await scene.stand(in: "valgrind", "#!/bin/bash\necho \"$*\" >> \"$(dirname \"$0\")/../executed\"\n")
                    var (_, countings) = try Fleet.Application.Allocations(count: true, path: ".").gathered()
                    try await Fleet.Application.Allocations.execute(&countings, scratch: ".", limit: 30)
                    #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/executed") == nil)
                    countings[0].grown = ["a": .init([.init(size: 1024, calls: 0, bytes: 0)])]
                    try await Fleet.Application.Allocations.execute(&countings, scratch: ".", limit: 30)
                    #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/executed") == "--version\n")
                    #expect(countings[0].grown["a"]?.amounts.map(\.instructions) == [nil])

                    try scene.write([
                        ".build/release/Kit Allocations-test-runner": "", "progress/tests": "of an earlier run\n",
                        "progress/callgrind": "part: 1\ndesc: Trigger: Client Request: a\t1024\ntotals: 7\n",
                    ])
                    try await scene.stand(in: "valgrind", "#!/bin/bash\necho run >> \"$(dirname \"$0\")/../executed\"\n[ \"$1\" = --version ]\n")
                    try await Fleet.Application.Allocations.execute(&countings, scratch: ".", limit: 30)
                    #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/executed") == "--version\nrun\nrun\n")
                    #expect(countings[0].grown["a"]?.amounts.map(\.instructions) == [nil])
                }
            }
        }

        @Test
        func `a call refused only at a larger size stays counted, and its growth is not measured`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            let growing = try #require(try scene.tests(growing: true)["Kit.sum(_:)"])
            let sum = try #require(try scene.tests()["Kit.sum(_:)"])
            try scene.answer([
                "build-1": Scene.refused(at: "Self.grown(\"\(growing)\"", "too large") + "\nexit 1",
                "test": Scene.counted(sum, 0),
            ])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.refused.isEmpty)
                    #expect(counting.unmeasured.map(\.reason) == [Refusal.refused(growth: "too large")])
                    #expect(counting.results.map(\.call) == ["Kit.sum(_:)"])
                }
            }
        }

        @Test
        func `a hand-written file that does not compile is left out and named, and the rest is counted`() async throws {
            let scene = try await Scene(Self.hand)
            defer { scene.remove() }
            try scene.answer([
                "build-1": Scene.printed(["/x/Tests/Kit Allocations/Written/Written Kit.size.swift:3:4: error: cannot find 'sise'"]) + "\nexit 1"
            ])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.written.isEmpty)
                    #expect(counting.broken == "Tests/Allocations/Kit/Kit.size.swift:3:4: error: cannot find 'sise'")
                    #expect(scene.calls.count { $0.hasPrefix("build ") } == 2)
                }
            }
        }

        @Test
        func `an error at no call ends the count: as a failure, or as a dependency that does not compile`() async throws {
            for (line, text) in [
                ("error: no such module 'X'", "failed: error: no such module 'X'"),
                ("/s/.build/checkouts/json/Sources/A.swift:1:2: error: bad", "notbuilt: json: /s/.build/checkouts/json/Sources/A.swift:1:2: error: bad"),
            ] {
                let scene = try await Scene(Self.hand)
                defer { scene.remove() }
                try scene.answer(["build": Scene.printed([line]) + "\nexit 1"])
                await #expect(processExitsWith: .success) { [scene = scene as Scene, text = text as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        let (settled, _) = try await Self.settled(in: scene)
                        #expect(Self.text(settled) == text)
                        #expect(scene.calls.count { $0.hasPrefix("build ") } == 1)
                    }
                }
            }
        }

        @Test
        func `a type name two modules share is written with its module, and where that fails without it`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            let sum = try #require(try scene.tests()["Kit.sum(_:)"])
            try scene.answer([
                "build-1": Scene.refused(at: "Self.record(\"\(sum)\"", "'Token' is ambiguous for type lookup in this context") + "\nexit 1",
                "build-2": "cat \"$tests/\"* > \"$root/shadowed\"\n"
                    + Scene.printed(["/x/Tests/Kit Allocations/\(Benchmark.Suite.names):1:2: error: no type named 'Token'"]) + "\nexit 1",
            ])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/shadowed")?.contains("private typealias Token = ") == true)
                    #expect(counting.shadowed.isEmpty)
                    #expect(counting.unnamed)
                    #expect(scene.calls.count { $0.hasPrefix("build ") } == 3)
                }
            }
        }

        @Test
        func `a dynamic library SwiftPM cannot link is left out, and nothing is run without it`() async throws {
            let manifest = Scene.manifest.replacing("name: \"Kit\", targets: [\"Kit\"])]", with: "name: \"Kit\", type: .dynamic, targets: [\"Kit\"])]")
            let scene = try await Scene(["Package.swift": manifest])
            defer { scene.remove() }
            try scene.answer(["build": Scene.printed(["error: module name \"Kit Core\" is not a valid identifier"]) + "\nexit 1"])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.unlinked)
                    #expect(!scene.calls.contains { $0.hasPrefix("test ") })
                }
            }
        }
    }

    extension `Fleet.Application.Allocations+settle Tests` {
        @Test
        func `a scratch package that does not resolve or take the checkout says why`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            try await scene.commit(origin: "https://github.com/rule-codes/kit")
            try scene.answer(["update-1": "echo 'error: no such branch' >&2; exit 1", "edit": "echo 'error: not a dependency' >&2; exit 1"])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let settled = try await Self.settled(in: scene).settled
                    #expect(Self.text(settled) == "failed: error: no such branch")
                    let command = Fleet.Application.Allocations(count: true, path: ".", repeats: 0)
                    var (source, countings) = try command.gathered()
                    source.location = "https://github.com/rule-codes/kit"
                    let error = await #expect(throws: Fleet::Fleet.Error.self) {
                        try await command.settled(&countings, source: &source, scratch: ".build/allocations")
                    }
                    #expect(error.map { "\($0)" }?.contains("cannot build kit from its checkout in the scratch package: error: not a dependency") == true)
                    #expect(scene.calls.contains("package --package-path .build/allocations unedit --force kit"))
                }
            }
        }

        @Test
        func `the packages beneath are resolved from the placed manifest and mirrors, and their types are learned`() async throws {
            let scene = try await Scene([
                "Sources/Kit/Kit.swift": "public import Lower\npublic enum Kit { public static func low(_ value: Low) -> Int { 0 } }\n",
                ".swiftpm/configuration/mirrors.json": "{\"object\": [], \"version\": 1}\n",
            ])
            defer { scene.remove() }
            try scene.answer([
                "update": """
                scratch="$root/kit/.build/allocations"
                cat "$scratch/Package.swift" "$scratch/.swiftpm/configuration/mirrors.json" > "$root/resolved"
                mkdir -p "$scratch/.build/checkouts/lower/Sources/Lower"
                echo 'let package = Package(name: "lower", products: [.library(name: "Lower", targets: ["Lower"])], targets: [.target(name: "Lower")])' > "$scratch/.build/checkouts/lower/Package.swift"
                echo 'public struct Low { public init(_ value: Int) {} }' > "$scratch/.build/checkouts/lower/Sources/Lower/Low.swift"
                """
            ])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.plan.calls.map(\.declaration) == ["Kit.low(_:)"])
                    let resolved = try #require(Fleet.CI.Command.text(atPath: "\(scene.root)/resolved"))
                    #expect(resolved.contains("name: \"kit-allocations\"") && resolved.hasSuffix("{\"object\": [], \"version\": 1}\n"))
                }
            }
        }

        @Test
        func `the versions a sweep listed are resolved, not updated`() async throws {
            let scene = try await Scene([".swiftpm/configuration/versions.json": "{\"version\": 3}\n"])
            defer { scene.remove() }
            try scene.answer(["resolve": "cp \"$root/kit/.build/allocations/Package.resolved\" \"$root/taken\""])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let settled = try await Self.settled(in: scene).settled
                    #expect(Self.text(settled) == "ran")
                    #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/taken") == "{\"version\": 3}\n")
                    #expect(!scene.calls.contains { $0.hasPrefix("package update") })
                }
            }
        }

        @Test
        func `a call that times out or stops the run is left out, and the rest is counted`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            let tests = try scene.tests()
            let size = try #require(tests["Kit.size()"])
            let sum = try #require(tests["Kit.sum(_:)"])
            let growing = try #require(try scene.tests(growing: true)["Kit.sum(_:)"])
            try scene.answer([
                "test-1": Scene.printed(["timedout", size, "30", "Kit"]) + "\nexit 1",
                "test-2": Scene.started(growing) + "\nexit 1",
                "test-3": Scene.started(sum) + "\nexit 1",
            ])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.timedOut == ["Kit.size()"])
                    #expect(counting.stopped == ["Kit.sum(_:)"])
                    #expect(counting.unmeasured.map(\.reason) == [Refusal.stopped])
                    #expect(counting.plan.calls.isEmpty)
                }
            }
        }

        @Test
        func `calls that stop the run are all found past those that ran, and one whole run without them counts the rest from one build`() async throws {
            let scene = try await Scene([
                "Sources/Kit/Kit.swift": "public enum Kit {\n    public static func a() -> Int { 0 }\n    public static func b() -> Int { 0 }\n    public static func c() -> Int { 0 }\n}\n"
            ])
            defer { scene.remove() }
            let tests = try scene.tests()
            let (a, b, c) = (try #require(tests["Kit.a()"]), try #require(tests["Kit.b()"]), try #require(tests["Kit.c()"]))
            func begun(_ names: Swift.String...) -> Swift.String {
                names.map { "echo '\($0)' >> \"$root/kit/.build/allocations/progress/tests\"\n" }.joined()
            }
            try scene.answer([
                "test-1": begun(a, b) + Scene.started(b) + "\nexit 1",
                "test-2": begun(c) + Scene.started(c) + "\nexit 1",
                "test-4": begun(a) + Scene.counted(a, 2),
            ])
            await #expect(processExitsWith: .success) { [scene = scene as Scene, a = a as Swift.String, b = b as Swift.String, c = c as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.stopped == ["Kit.b()", "Kit.c()"])
                    #expect(counting.results.map(\.call) == ["Kit.a()"])
                    #expect(scene.calls.count { $0.hasPrefix("build ") } == 1)
                    typealias Halted = Fleet.Application.Allocations.Halted
                    let skipped = scene.calls.filter { $0.hasPrefix("test ") }.map { call in [a, b, c].map { call.contains(Halted.escaped($0)) } }
                    #expect(skipped == [[false, false, false], [true, true, false], [true, true, true], [false, true, true]])
                }
            }
        }

        @Test
        func `a call that stopped one test program is not passed over when another program stopped after it`() async throws {
            let scene = try await Scene([
                "Sources/Kit/Kit.swift": "public enum Kit {\n    public static func a() -> Int { 0 }\n    public static func b() -> Int { 0 }\n}\n"
            ])
            defer { scene.remove() }
            let tests = try scene.tests()
            let (a, b) = (try #require(tests["Kit.a()"]), try #require(tests["Kit.b()"]))
            let begun = "printf '%s\\n' '\(a)' '\(b)' >> \"$root/kit/.build/allocations/progress/tests\"\n"
            try scene.answer([
                "test-1": begun + Scene.started(a) + "\n" + Scene.started(b) + "\nexit 1",
                "test-2": Scene.started(a) + "\nexit 1",
            ])
            await #expect(processExitsWith: .success) { [scene = scene as Scene, a = a as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.stopped == ["Kit.b()", "Kit.a()"])
                    let runs = scene.calls.filter { $0.hasPrefix("test ") }
                    #expect(runs.map { $0.contains(Fleet.Application.Allocations.Halted.escaped(a)) } == [false, false])
                }
            }
        }

        @Test
        func `the counted calls run with a bounded address space, so that threads a call leaves behind end its own process`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            try scene.answer(["test": "ulimit -v > \"$root/room\""])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    _ = try await Self.settled(in: scene)
                    #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/room") == "\(Fleet.Application.Allocations.room)\n")
                }
            }
        }

        @Test
        func `a hand-written call that hangs or stops the run is skipped by name in the next run`() async throws {
            for (line, why) in [
                (Scene.started("size by hand") + "\n" + Scene.printed(["timedout", "Kit.size()", "30", "Kit"]), "timed out"),
                (Scene.printed(["stuck", "size by hand()", "90", "Kit"]), "timed out"),
                (Scene.started("size by hand"), "stopped the run"),
                ("echo 'size by hand' >> \"$root/kit/.build/allocations/progress/tests\"\necho 'rule: no output for 330 s'", "timed out"),
            ] {
                let scene = try await Scene(Self.hand)
                defer { scene.remove() }
                try scene.answer(["test-1": line + "\nexit 1"])
                await #expect(processExitsWith: .success) { [scene = scene as Scene, why = why as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        let (settled, counting) = try await Self.settled(in: scene)
                        #expect(Self.text(settled) == "ran")
                        #expect(counting.halted.map(\.text) == ["the hand-written counted call \"size by hand\" \(why)"])
                        #expect(scene.calls.last { $0.hasPrefix("test ") }?.contains("--skip /`?size by hand`?\\(") == true)
                    }
                }
            }
        }

        @Test
        func `a run stopped by a call no file holds ends the count and names the call`() async throws {
            for (line, reason) in [
                (Scene.printed(["timedout", "Kit.lost()", "30", "Kit"]), "the hand-written counted call \"Kit.lost()\" timed out"),
                (Scene.printed(["stuck", "lost", "90", "Kit"]), "the hand-written counted call \"lost\" timed out"),
                (Scene.started("lost"), "the hand-written counted call \"lost\" stopped the run"),
                ("echo 'rule: no output for 330 s'", "the run of the counted calls ended no test in 330 s"),
                ("echo lost >> \"$root/kit/.build/allocations/progress/tests\"\necho 'rule: no output for 330 s'", "the hand-written counted call \"lost\" timed out"),
            ] {
                let scene = try await Scene(Self.hand)
                defer { scene.remove() }
                try scene.answer(["test": line + "\nexit 1"])
                await #expect(processExitsWith: .success) { [scene = scene as Scene, reason = reason as Swift.String] in
                    try await Fleet.Instance.$current.withValue(.tested) {
                        let settled = try await Self.settled(in: scene).settled
                        #expect(Self.text(settled) == "stopped: \(reason)")
                    }
                }
            }
        }

        @Test
        func `a call that stopped the run is run again with another value in place of one built from no argument`() async throws {
            let scene = try await Scene([
                "Sources/Kit/Kit.swift": "public struct Big { public init() {}; public init(_ value: Int) {} }\npublic func divide(by divisor: Big) {}\n"
            ])
            defer { scene.remove() }
            let test = try #require(try scene.tests()["divide(by:)"])
            try scene.answer(["test-1": Scene.started(test) + "\nexit 1"])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.spent == ["bare Big"])
                    #expect(counting.stopped.isEmpty)
                    #expect(counting.plan.calls.contains { $0.declaration == "divide(by:)" })
                }
            }
        }

        @Test
        func `a call the run goes silent at is left out as timed out`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            let size = try #require(try scene.tests()["Kit.size()"])
            try scene.answer(["test-1": "echo '\(size)' >> \"$root/kit/.build/allocations/progress/tests\"\necho 'rule: no output for 330 s'\nexit 1"])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.timedOut == ["Kit.size()"])
                    #expect(counting.plan.calls.map(\.declaration) == ["Kit.sum(_:)"])
                }
            }
        }

        @Test
        func `a value whose initializer throws in the run is left out, and the count goes on`() async throws {
            let scene = try await Scene([
                "Sources/Kit/Kit.swift": """
                public struct Failure: Error {}
                public struct Token { public init(name: Int) throws(Failure) {} }
                public enum Kit {
                    public static func read(_ token: Token) -> Int { 0 }
                    public static func size() -> Int { 0 }
                }

                """
            ])
            defer { scene.remove() }
            try scene.answer([
                "test-1": """
                line=$(grep -n 'try! Token(name:' "$tests/Kit Allocations.swift" | head -1 | cut -d: -f1)
                echo "Kit_Allocations/Kit Allocations.swift:$line: Fatal error: 'try!' expression unexpectedly raised an error"
                exit 1
                """
            ])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    let (settled, counting) = try await Self.settled(in: scene)
                    #expect(Self.text(settled) == "ran")
                    #expect(counting.uncounted.first { $0.declaration == "Kit.read(_:)" }?.reason == Refusal.threw)
                    #expect(scene.calls.count { $0.hasPrefix("test ") } == 2)
                }
            }
        }

        @Test
        func `a second placement writes only what changed and removes only what no longer belongs`() async throws {
            let scene = try await Scene(Self.hand)
            defer { scene.remove() }
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    var (source, countings) = try Fleet.Application.Allocations(count: true, path: ".").gathered()
                    let tests = ".build/allocations/Tests/Kit Allocations"
                    try Fleet.Application.Allocations.place(countings, source: source, scratch: ".build/allocations")
                    try scene.write([".build/allocations/Tests/Gone Allocations/Gone.swift": "", ".build/allocations/Tests/Kit Allocations/Names.swift": ""])
                    let aged = try await Fleet.Application.Sweep.Lint.run(["find", ".build/allocations", "-type", "f", "-exec", "touch", "-d", "@1000", "{}", "+"])
                    #expect(aged.code == 0, "\(aged.err)")
                    countings[0].plan = countings[0].plan.removing(values: [], calls: Swift.Set(countings[0].plan.calls.prefix(1).map(\.test)))
                    try Fleet.Application.Allocations.place(countings, source: source, scratch: ".build/allocations")
                    func modified(_ file: Swift.String) async throws -> Swift.String {
                        let found = try await Fleet.Application.Sweep.Lint.run(["stat", "-c", "%Y", file])
                        return Swift.String(found.out.filter { !$0.isWhitespace })
                    }
                    #expect(try await modified("\(tests)/Kit Allocations.swift") != "1000")
                    #expect(try await modified("\(tests)/Written/Written Kit.size.swift") == "1000")
                    #expect(try await modified(".build/allocations/Package.swift") == "1000")
                    #expect(Fleet.CI.Command.text(atPath: "\(tests)/Names.swift") == nil)
                    #expect(Fleet.CI.Command.text(atPath: ".build/allocations/Tests/Gone Allocations/Gone.swift") == nil)
                }
            }
        }

        @Test
        func `the repeats run only the calls whose count can still fall`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            let tests = try scene.tests()
            let size = try #require(tests["Kit.size()"])
            let sum = try #require(tests["Kit.sum(_:)"])
            try scene.answer(["test": Scene.counted(size, 0) + "\n" + Scene.counted(sum, 2)])
            await #expect(processExitsWith: .success) { [scene = scene as Scene, size = size as Swift.String, sum = sum as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    let command = Fleet.Application.Allocations(count: true, path: ".", repeats: 2)
                    var (source, countings) = try command.gathered()
                    _ = try await command.settled(&countings, source: &source, scratch: ".build/allocations")
                    let runs = scene.calls.filter { $0.hasPrefix("test ") }
                    #expect(runs.count == 3)
                    #expect(
                        runs.dropFirst().allSatisfy {
                            $0.contains("--filter") && $0.contains(Fleet.Application.Allocations.Halted.escaped(sum)) && !$0.contains(Fleet.Application.Allocations.Halted.escaped(size))
                        },
                        "\(runs)"
                    )
                }
            }
        }

        @Test
        func `no repeat runs when no count can fall`() async throws {
            let scene = try await Scene()
            defer { scene.remove() }
            let tests = try scene.tests()
            let size = try #require(tests["Kit.size()"])
            let sum = try #require(tests["Kit.sum(_:)"])
            try scene.answer(["test": Scene.counted(size, 0) + "\n" + Scene.counted(sum, 0)])
            await #expect(processExitsWith: .success) { [scene = scene as Scene] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try scene.enter()
                    let command = Fleet.Application.Allocations(count: true, path: ".", repeats: 9)
                    var (source, countings) = try command.gathered()
                    _ = try await command.settled(&countings, source: &source, scratch: ".build/allocations")
                    #expect(scene.calls.count { $0.hasPrefix("test ") } == 1)
                }
            }
        }
    }
#endif
