#if Command
    import Source
    import Source_Swift
    import Tagged
    import Git
    import Fleet
    import Fleet_Counted
    import Benchmark_Suite
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Allocations+timeout Tests` {
        static let gate = """
            import Synchronization

            public final class Gate: Sendable {
                let stops = Atomic<Int>(0)

                public init() {}

                /// Ends each run that started before it.
                public func stop() {
                    stops.add(1, ordering: .releasing)
                }

                /// Runs until another thread calls `stop()`.
                public func run() {
                    let seen = stops.load(ordering: .acquiring)
                    while stops.load(ordering: .acquiring) == seen {}
                }
            }
            """

        @Test
        func `only a dynamic library is left out, with its reason, when a package it links gets a module name with a space`() {
            let failed = "\u{1B}[0merror: module name \"Standard Library Extensions Span\" is not a valid identifier\nerror: Build failed\n"
            for (dynamic, output, unlinked) in [(true, failed, true), (false, failed, false), (true, "error: Build failed\n", false)] {
                var counting = Fleet.Application.Allocations.Counting(
                    library: .init(product: "Gate", target: "Gate", path: "Sources/Gate", dynamic: dynamic),
                    declarations: Source::Source.Swift.declarations(in: Self.gate),
                    types: Source::Source.Swift.types(in: Self.gate),
                    written: [],
                    recorded: []
                )
                let taken = counting.take(unlinked: output)
                #expect(taken == unlinked)
                #expect(counting.live == !unlinked)
                #expect(counting.uncounted.contains { $0.declaration == "Gate.run()" && $0.reason == Source::Source.Swift.Plan.Refusal.unlinked } == unlinked)
                let again = counting.take(unlinked: output)
                #expect(!again)
            }
            #expect(Source::Source.Swift.Plan.Refusal.Cause(reason: Source::Source.Swift.Plan.Refusal.unlinked) == .tool)
        }

        @Test
        func `a timed-out call is taken out of the plan and not counted, as timed out`() {
            let library = Fleet.Counted.Manifest.Library(product: "Gate", target: "Gate", path: "Sources/Gate")
            var counting = Fleet.Application.Allocations.Counting(
                library: library,
                declarations: Source::Source.Swift.declarations(in: Self.gate),
                types: Source::Source.Swift.types(in: Self.gate),
                written: [],
                recorded: []
            )
            guard let run = counting.plan.calls.first(where: { $0.declaration == "Gate.run()" }) else {
                Issue.record("no call of Gate.run()")
                return
            }
            let unknown = counting.take(timedOut: [run.test, "a hand-written call"])
            #expect(unknown == ["a hand-written call"])
            #expect(!counting.plan.calls.contains { $0.test == run.test })
            #expect(counting.uncounted.contains { $0.declaration == "Gate.run()" && $0.reason == Source::Source.Swift.Plan.Refusal.timedOut })
        }

        @Test
        func `a growth test that stopped the run is taken out and not measured, as stopped`() {
            let source = """
                public enum Kit {
                    public static func sum(_ values: [Int]) -> Int { 0 }
                }
                """
            var counting = Fleet.Application.Allocations.Counting(
                library: .init(product: "Kit", target: "Kit", path: "Sources/Kit"),
                declarations: Source::Source.Swift.declarations(in: source),
                types: Source::Source.Swift.types(in: source),
                written: [],
                recorded: []
            )
            guard let grown = counting.plan.growth.first else {
                Issue.record("no growth test of Kit.sum(_:)")
                return
            }
            let unknown = counting.take(stopped: "a hand-written call")
            let taken = counting.take(stopped: grown.test)
            #expect(!unknown)
            #expect(taken)
            #expect(counting.plan.growth.isEmpty)
            #expect(counting.plan.calls.count == 1)
            #expect(counting.unmeasured.map(\.reason) == [Source::Source.Swift.Plan.Refusal.stopped])
        }

        @Test
        func `a growth test that ends only at its largest size is counted again at the sizes it had`() {
            let source = """
                public enum Kit {
                    public static func sum(_ values: [Int]) -> Int { 0 }
                }
                """
            var counting = Fleet.Application.Allocations.Counting(
                library: .init(product: "Kit", target: "Kit", path: "Sources/Kit"),
                declarations: Source::Source.Swift.declarations(in: source),
                types: Source::Source.Swift.types(in: source),
                written: [],
                recorded: []
            )
            guard let test = counting.plan.growth.first?.test else {
                Issue.record("no growth test of Kit.sum(_:)")
                return
            }
            counting.grown[test] = .init([.init(size: 1024, calls: 0, bytes: 0), .init(size: 2048, calls: 0, bytes: 0)])
            let unknown = counting.take(timedOut: [test])
            #expect(unknown.isEmpty)
            #expect(counting.plan.growth.first?.sizes.map(\.size) == [1024, 2048])
            #expect(counting.unmeasured.isEmpty)
            let again = counting.take(timedOut: [test])
            #expect(again.isEmpty)
            #expect(counting.plan.growth.isEmpty)
            #expect(counting.unmeasured.map(\.reason) == [Source::Source.Swift.Plan.Refusal.timedOut])
        }

        @Test
        func `a value whose initializer threw is made with the next throwing initializer`() {
            let source = """
                public struct Failure: Error {}
                public struct Token {
                    public init(name: String) throws(Failure) {}
                    public init(number: Int) throws(Failure) {}
                }
                public enum Kit {
                    public static func read(_ token: Token) -> Int { 0 }
                }
                """
            var counting = Fleet.Application.Allocations.Counting(
                library: .init(product: "Kit", target: "Kit", path: "Sources/Kit"),
                declarations: Source::Source.Swift.declarations(in: source),
                types: Source::Source.Swift.types(in: source),
                written: [],
                recorded: []
            )
            guard let first = counting.plan.values.first(where: { $0.expression.hasPrefix("try! Token(name:") }) else {
                Issue.record("no value of Token from its first initializer: \(counting.plan.values.map(\.expression))")
                return
            }
            let again = counting.take(trapped: first.name)
            #expect(again)
            guard let second = counting.plan.values.first(where: { $0.expression.hasPrefix("try! Token(number:") }) else {
                Issue.record("no value of Token from its second initializer: \(counting.plan.values.map(\.expression))")
                return
            }
            #expect(counting.plan.calls.contains { $0.declaration == "Kit.read(_:)" })
            let last = counting.take(trapped: second.name)
            #expect(last)
            #expect(counting.uncounted.contains { $0.declaration == "Kit.read(_:)" && $0.reason == Source::Source.Swift.Plan.Refusal.threw })
        }

        @Test
        func `a value whose initializer threw on a short array is made with a longer one`() {
            let source = """
                public struct Failure: Error {}
                public struct Digest {
                    public init(bytes: [UInt8]) throws(Failure) {}
                }
                public enum Kit {
                    public static func read(_ digest: Digest) -> Int { 0 }
                }
                """
            var counting = Fleet.Application.Allocations.Counting(
                library: .init(product: "Kit", target: "Kit", path: "Sources/Kit"),
                declarations: Source::Source.Swift.declarations(in: source),
                types: Source::Source.Swift.types(in: source),
                written: [],
                recorded: []
            )
            guard let short = counting.plan.values.first(where: { $0.maker != nil }) else {
                Issue.record("no value has a longer array after it")
                return
            }
            let first = counting.take(trapped: short.name)
            #expect(first)
            #expect(counting.plan.values.contains { $0.expression.contains("count: 32") })
            #expect(counting.plan.calls.contains { $0.declaration == "Kit.read(_:)" })
        }

        @Test(.timeLimit(.minutes(30)), .bug("https://github.com/rule-codes/Issues/issues/448"))
        func `a count run of a package with a call that blocks until stopped ends, and reports that call as timed out`() async throws {
            let root = "/tmp/rule-allocations-timeout-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            defer { Fleet.Application.Sweep.remove(root) }
            let checkout = "\(root)/gate"
            try Fleet.Application.Allocations.create("\(checkout)/Sources/Gate")
            let manifest = """
                // swift-tools-version: 6.4

                import PackageDescription

                let package = Package(
                    name: "gate",
                    platforms: [.macOS(.v27)],
                    products: [.library(name: "Gate", targets: ["Gate"])],
                    targets: [.target(name: "Gate")],
                    swiftLanguageModes: [.v6]
                )

                """
            try Fleet.Application.Rename.write(manifest, to: Fleet.Application.Compose.path("\(checkout)/Package.swift"))
            try Fleet.Application.Rename.write(Self.gate, to: Fleet.Application.Compose.path("\(checkout)/Sources/Gate/Gate.swift"))

            for step in [
                ["git", "-C", checkout, "init", "--initial-branch=main"],
                ["git", "-C", checkout, "add", "."],
                ["git", "-C", checkout, "-c", "user.name=test", "-c", "user.email=test@example.com", "commit", "--message=gate"],
            ] {
                let run = try await Fleet.Application.Sweep.Lint.run(step)
                #expect(run.code == 0, "\(step): \(run.err)")
            }
            let scratch = "\(root)/build/allocations"
            try Fleet.Application.Allocations.create("\(scratch)/.swiftpm/configuration")
            let mirrors = """
                {"object":[{"original":"https://github.com/rule-codes/gate","mirror":"\(checkout)"}],"version":1}
                """
            try Fleet.Application.Rename.write(mirrors, to: Fleet.Application.Compose.path("\(scratch)/.swiftpm/configuration/mirrors.json"))

            let command = Fleet.Application.Allocations(build: "\(root)/build", count: true, path: checkout, limit: 5)
            var (source, countings) = try command.gathered()
            let settled = try await command.settled(&countings, source: &source, scratch: scratch)

            guard case .ran = settled else {
                Issue.record("the count run did not run to its end: \(settled)")
                return
            }
            let uncounted = countings.flatMap(\.uncounted)
            #expect(uncounted.contains { $0.declaration == "Gate.run()" && $0.reason == Source::Source.Swift.Plan.Refusal.timedOut })
            #expect(countings.flatMap(\.results).contains { $0.call == "Gate.stop()" })
        }
    }
#endif
