#if Command
    import Source
    import Source_Swift
    import Git
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Tagged
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Allocations.Counting Tests` {
        typealias Refusal = Source::Source.Swift.Plan.Refusal

        static func counting(_ source: Swift.String, recorded: Swift.Set<Swift.String> = []) -> Fleet.Application.Allocations.Counting {
            .init(
                library: .init(product: "Kit", target: "Kit", path: "Sources/Kit"),
                declarations: Source::Source.Swift.declarations(in: source),
                types: Source::Source.Swift.types(in: source),
                written: [],
                recorded: recorded
            )
        }

        @Test
        func `a type name is written with its module once, and not again after that failed`() {
            var counting = Self.counting("public enum Kit { public static func size() -> Int { 0 } }")
            let isNew = counting.take(ambiguous: ["Token", "Map"])
            #expect(isNew)
            #expect(counting.shadowed == ["Map", "Token"])
            #expect(["Map", "Token"].allSatisfy(counting.names.contains))
            let isKnown = counting.take(ambiguous: ["Map"])
            #expect(!isKnown)
            let error = "/x/Tests/Kit Allocations/\(Benchmark.Suite.names):1:2: error: no type"
            let isOther = counting.take(unnamed: "error: other")
            #expect(!isOther)
            let isUnnamed = counting.take(unnamed: error)
            #expect(isUnnamed)
            #expect(counting.shadowed.isEmpty)
            let isAgain = counting.take(unnamed: error)
            #expect(!isAgain)
            let isLater = counting.take(ambiguous: ["Set"])
            #expect(!isLater)
        }

        @Test
        func `a growth test whose value throws, or that stops at its largest size, is told apart from its call`() throws {
            var counting = Self.counting(
                """
                public struct Failure: Error {}
                public struct Token { public init(name: Int) throws(Failure) {} }
                public enum Kit {
                    public static func read(_ token: Token, _ values: [Int]) -> Int { 0 }
                    public static func sum(_ values: [Int]) -> Int { 0 }
                }
                """
            )
            let token = try #require(counting.plan.values.first { $0.expression.hasPrefix("try! Token(name:") }).name
            let isTaken = counting.take(trapped: token)
            #expect(isTaken)
            #expect(counting.threw == ["Kit.read(_:_:)"])
            #expect(counting.unmeasured.map { "\($0.declaration): \($0.reason)" } == ["Kit.read(_:_:): \(Refusal.threw)"])

            let sum = try #require(counting.plan.growth.first).test
            counting.grown[sum] = .init([.init(size: 1024, calls: 0, bytes: 0), .init(size: 2048, calls: 0, bytes: 0)])
            let isKept = counting.take(stopped: sum)
            #expect(isKept)
            #expect(counting.plan.growth.first?.sizes.count == 2)
            #expect(counting.unmeasured.count == 1)
        }

        @Test
        func `a call counted by hand has no growth test, and its growth is listed as not measured`() {
            let source = """
                public enum Kit {
                    public static func read(_ values: [Int]) -> Int { 0 }
                    public static func sum(_ values: [Int]) -> Int { 0 }
                }
                """
            let counting = Self.counting(source, recorded: ["Kit.read(_:)"])
            #expect(counting.byHand == ["Kit.read(_:)"])
            #expect(counting.plan.growth.map(\.declaration) == ["Kit.sum(_:)"])
            #expect(counting.unsized.map { "\($0.declaration): \($0.reason)" } == ["Kit.read(_:): \(Refusal.byHand)"])
        }

        @Test
        func `a case is no declaration to count, and one that is not on this platform is absent`() {
            var counting = Self.counting(
                "public enum Kit {\n    case one, two, three\n    public static func size() -> Int { 0 }\n    #if os(Windows)\n    public static func only() -> Int { 0 }\n    #endif\n}\n"
            )
            #expect(counting.declared == 2)
            #expect(counting.conditions == ["(os(Windows))"])
            #expect(counting.absent.isEmpty)
            counting.decided = ["(os(Windows))": false]
            #expect(counting.absent == ["Kit.only()"])
        }

        @Test
        func `the growth of a declaration that is not on this platform has no reason to give`() {
            var counting = Self.counting(
                "public enum Kit {\n    public static func sum(_ a: [Int]) -> Int { 0 }\n    #if canImport(Metal)\n    public static func only(_ a: [Int]) -> Int { 0 }\n    #endif\n}\n"
            )
            counting.unmeasured = [("Kit.sum(_:)", Refusal.threw), ("Kit.only(_:)", Refusal.refused(growth: "no member"))]
            #expect(counting.unsized.map(\.declaration) == ["Kit.sum(_:)", "Kit.only(_:)"])
            counting.decided = ["(canImport(Metal))": false]
            #expect(counting.unsized.map(\.declaration) == ["Kit.sum(_:)"])
        }

        @Test
        func `the initializer that threw is that of the named value, not of another one`() throws {
            var counting = Self.counting(
                """
                public struct Failure: Error {}
                public struct Token {
                    public init(name: String) throws(Failure) {}
                    public init(number: Int) throws(Failure) {}
                }
                public enum Kit { public static func read(_ values: [Int], _ token: Token) -> Int { 0 } }
                """
            )
            let first = try #require(counting.plan.values.first { $0.expression.hasPrefix("try! Token(name:") })
            #expect(counting.plan.values.first != first)
            let isTaken = counting.take(trapped: first.name)
            #expect(isTaken)
            #expect(counting.plan.values.contains { $0.expression.hasPrefix("try! Token(number:") })
            #expect(counting.plan.calls.map(\.declaration).contains("Kit.read(_:_:)"))
        }

        @Test
        func `the failures of a count are its hand-written calls, or the one error of a file that does not compile`() {
            var counting = Self.counting("public enum Kit {}")
            counting.halted = [.init(test: "a", name: "a", why: "timed out")]
            counting.unread = ["Self.record(name)"]
            #expect(counting.failures == ["the hand-written counted call \"a\" timed out", Benchmark.Suite.Records.advice(for: "Self.record(name)")])
            counting.broken = "error: b"
            #expect(counting.failures == ["the hand-written file of Kit does not compile: error: b", Benchmark.Suite.Records.advice(for: "Self.record(name)")])
        }

        @Test
        func `a value no plan has traps nothing`() {
            var counting = Self.counting("public enum Kit { public static func size() -> Int { 0 } }")
            let isTrapped = counting.take(trapped: "value 1")
            #expect(!isTrapped)
            #expect(counting.plan.calls.count == 1)
        }

        @Test
        func `a call halts once, and only where a file holds its test`() {
            var counting = Self.counting("public enum Kit {}")
            let text = "extension Allocations { @Test func `a b`() { Self.record(\"Kit.a()\", expected: 0) {} } }"
            let isUnheld = counting.take(halted: "c", why: "timed out", among: [text])
            #expect(!isUnheld)
            let isHalted = counting.take(halted: "a b", why: "timed out", among: ["", text])
            #expect(isHalted)
            let isTwice = counting.take(halted: "a b", why: "stopped the run", among: [text])
            #expect(!isTwice)
            #expect(counting.halted.map(\.text) == ["the hand-written counted call \"a b\" timed out"])
        }

        @Test
        func `an unlinked library counts nothing by hand either`() {
            var counting = Self.counting("public enum Kit { public static func size() -> Int { 0 } }", recorded: ["Kit.size()"])
            counting.unlinked = true
            #expect(counting.uncounted.map(\.reason) == [Refusal.unlinked])
            counting.unlinked = false
            counting.counts = ["Kit.size()": 0]
            counting.timedOut = ["Kit.size()", "Kit.a()"]
            counting.threw = ["Kit.size()", "Kit.b()"]
            counting.stopped = ["Kit.size()", "Kit.c()"]
            #expect(counting.uncounted.map(\.reason) == [Refusal.timedOut, Refusal.threw, Refusal.stopped])
        }

        @Test
        func `growth is given at the two sizes it was read at, in the order of the calls`() {
            var counting = Self.counting("public enum Kit { public static func sum(_ a: [Int]) -> Int { 0 }\npublic static func all(_ a: [Int]) -> Int { 0 } }")
            #expect(counting.growth.isEmpty)
            for growth in counting.plan.growth {
                counting.grown[growth.test] = .init([.init(size: 1024, calls: 1, bytes: 2), .init(size: 2048, calls: 3, bytes: 4)])
            }
            #expect(counting.growth.map(\.call) == ["Kit.all(_:)", "Kit.sum(_:)"])
            #expect(counting.growth.first?.large.calls == 3)
        }

        @Test
        func `a call of two sizes that grows past linear only in both is given with the product of them`() throws {
            var counting = Self.counting("public enum Kit { public static func pair(_ a: [Int], _ b: [Int]) -> Int { 0 } }")
            for growth in counting.plan.growth {
                let large = growth.input == nil ? 100 : 2
                counting.grown[growth.test] = .init([.init(size: 1024, calls: 1, bytes: 1), .init(size: 2048, calls: large, bytes: large)])
            }
            let grown = try #require(counting.growth.first)
            #expect(grown.product?.large.calls == 100)
            #expect(grown.large.calls == 2)
        }

        @Test
        func `the static and the instance function of one name are both named, in the order of their calls`() {
            let counting = Self.counting("public struct Kit { public func size() -> Int { 0 }\npublic static func size() -> Int { 0 } }")
            #expect(counting.named("Kit.size()").map(\.call) == ["Kit.size()", "static Kit.size()"])
        }

        @Test
        func `a hand-written count is of the function that records it, in the file that has it`() throws {
            let file = "/tmp/rule-allocations-written-\(Swift.UInt.random(in: 0...Swift.UInt.max)).swift"
            defer { Fleet.Application.Sweep.remove(file) }
            try Fleet.Application.Compose.write(#"extension Allocations { @Test func bySize() { Self.record("Kit.size()", expected: 0) {} } }"#, at: file)
            var counting = Self.counting("public enum Kit {}")
            counting.written = [file]
            let result = Fleet.Application.Allocations.Counting.Result(
                call: "Kit.size()",
                count: 1,
                expected: 0,
                byHand: true,
                key: "bySize",
                named: .init(target: "Kit", call: "Kit.size()"),
                values: ""
            )
            #expect(try Fleet.Application.Allocations.function(of: result, in: counting) == "bySize")
        }

        @Test
        func `a call that only allocated while growing can still fall on a repeat`() throws {
            var counting = Self.counting("public enum Kit { public static func sum(_ a: [Int]) -> Int { 0 } }")
            counting.grown = [
                "grows": .init([.init(size: 1024, calls: 0, bytes: 2), .init(size: 2048, calls: 0, bytes: 2)]),
                "still": .init([.init(size: 1024, calls: 0, bytes: 0), .init(size: 2048, calls: 0, bytes: 0)]),
            ]
            let patterns = try #require(try Fleet.Application.Allocations.falling([counting]))
            #expect(patterns.contains { $0.contains("grows") })
            #expect(!patterns.contains { $0.contains("still") })
        }
    }
#endif
