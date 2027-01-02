#if Command
    #if os(Linux)
        import Glibc
    #elseif os(Windows)
        import ucrt
    #else
        import Darwin
    #endif
    import Git
    import JSON
    import Fleet
    import Fleet_Counted
    import Source
    import Source_Swift
    import Tagged
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(
        .instance,
        .serialized,
        Fleet.Application.Allocations.Built(at: "/tmp/rule-allocations-built-\(Swift.UInt.random(in: 0...Swift.UInt.max))"),
        .bug("https://github.com/rule-codes/Issues/issues/448")
    )
    struct `Fleet.Application.Allocations+run Tests` {
        static let manifest = """
            // swift-tools-version: 6.4

            import PackageDescription

            let package = Package(
                name: "gate",
                platforms: [.macOS(.v27)],
                products: [.library(name: "Gate", targets: ["Gate"])],
                targets: [
                    .target(name: "Gate", dependencies: ["Gate Contracts 1"]),
                    .target(name: "Gate Contracts 1"),
                ],
                swiftLanguageModes: [.v6]
            )

            """

        static let gate = """
            @_exported public import Gate_Contracts_1

            public enum Gate {
                public static func fall(_ number: Int) -> Int {
                    precondition(number > 1_000_000, "too small")
                    return number
                }
                public static func kept() -> Int { 1 }
            }

            """

        static let contracts = """
            public struct Contract {
                public init() {}
                public func signed() -> Int { 2 }
            }

            """

        static let written = """
            #if (os(macOS) || os(Linux)) && !DEBUG
                import Benchmark
                import Dispatch
                import Gate
                import Testing

                extension Allocations {
                    @Test
                    func `Contract.signed() falls`() {
                        Self.record("Contract.signed()", expected: 0) { Benchmark.consume(Gate.fall(1)) }
                    }

                    @Test
                    func `Gate.kept() waits before it is counted`() {
                        DispatchSemaphore(value: 0).wait()
                        Self.record("Gate.kept()", expected: 0) { Benchmark.consume(Gate.kept()) }
                    }
                }
            #endif

            """

        static func place(_ files: [Swift.String: Swift.String], in checkout: Swift.String) throws {
            for (path, text) in files {
                let folder = path.split(separator: "/").dropLast().joined(separator: "/")
                try Fleet.Application.Allocations.create(folder.isEmpty ? checkout : "\(checkout)/\(folder)")
                try Fleet.Application.Rename.write(text, to: Fleet.Application.Compose.path("\(checkout)/\(path)"))
            }
        }

        static func committed(
            _ files: [Swift.String: Swift.String],
            under root: Swift.String,
            building build: Swift.String
        ) async throws -> (checkout: Swift.String, scratch: Swift.String) {
            let checkout = "\(root)/gate"
            try Self.place(files, in: checkout)
            for step in [
                ["git", "-C", checkout, "init", "--initial-branch=main"],
                ["git", "-C", checkout, "add", "."],
                ["git", "-C", checkout, "-c", "user.name=test", "-c", "user.email=test@example.com", "commit", "--message=gate"],
            ] {
                let run = try await Fleet.Application.Sweep.Lint.run(step)
                #expect(run.code == 0, "\(step): \(run.err)")
            }
            let scratch = "\(build)/allocations"
            try Fleet.Application.Allocations.create("\(scratch)/.swiftpm/configuration")
            let mirrors = """
                {"object":[{"original":"https://github.com/rule-codes/gate","mirror":"\(checkout)"}],"version":1}
                """
            try Fleet.Application.Rename.write(mirrors, to: Fleet.Application.Compose.path("\(scratch)/.swiftpm/configuration/mirrors.json"))
            return (checkout, scratch)
        }

        static let parts = [
            "Package.swift": """
            // swift-tools-version: 6.4

            import PackageDescription

            let package = Package(
                name: "gate",
                platforms: [.macOS(.v27)],
                products: [.library(name: "Gate", targets: ["Gate"])],
                targets: [.target(name: "Gate", dependencies: ["Low"]), .target(name: "Low")],
                swiftLanguageModes: [.v6]
            )

            """,
            "Sources/Low/Low.swift": """
            public struct Split<Base: Sequence> {
                @usableFromInline enum Separation {
                    case element(Base.Element, equals: (Base.Element, Base.Element) -> Bool)
                    case predicate((Base.Element) -> Bool)
                }
                public struct Iterator {
                    @usableFromInline var base: Base.Iterator
                    @usableFromInline var remaining: Int
                    @usableFromInline let separation: Separation
                    @usableFromInline var finished: Bool
                    @inlinable init(base: Base.Iterator, separation: Separation) {
                        self.base = base
                        self.remaining = .max
                        self.separation = separation
                        self.finished = false
                    }
                }
                @usableFromInline let base: Base
                @usableFromInline let separation: Separation
                @inlinable public init(_ base: Base, where separates: @escaping (Base.Element) -> Bool) {
                    self.base = base
                    self.separation = .predicate(separates)
                }
                @inlinable public func makeIterator() -> Iterator { Iterator(base: base.makeIterator(), separation: separation) }
            }

            """,
            "Sources/Gate/Gate.swift": """
            public import Low

            public struct Parts<Base: Sequence> {
                public struct Iterator {
                    @usableFromInline var inner: Split<Base>.Iterator
                    @inlinable init(inner: Split<Base>.Iterator) { self.inner = inner }
                }
                @usableFromInline let inner: Split<Base>
                @inlinable public init(_ base: Base, where separates: @escaping (Base.Element) -> Bool) {
                    inner = Split(base, where: separates)
                }
                @inlinable public func makeIterator() -> Iterator { Iterator(inner: inner.makeIterator()) }
            }

            """,
            "Tests/Allocations/Gate/Written.swift": """
            #if (os(macOS) || os(Linux)) && !DEBUG
                import Benchmark
                import Gate
                import Testing

                extension Allocations {
                    @Test
                    func `the iterator of a generic sequence`() {
                        let base = Parts(stride(from: 0, to: 5, by: 1).lazy) { $0 == 2 }
                        Self.record("Parts.makeIterator()", expected: 0) { Benchmark.consume(base.makeIterator()) }
                    }
                }
            #endif

            """,
        ]

        static let single = """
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

        static let blocking = """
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

        static let typed = [
            "Package.swift": """
            // swift-tools-version: 6.4

            import PackageDescription

            let package = Package(
                name: "gate",
                platforms: [.macOS(.v27)],
                products: [.library(name: "Gate", targets: ["Gate"])],
                targets: [.target(name: "Gate", dependencies: ["Gate Types"]), .target(name: "Gate Types")],
                swiftLanguageModes: [.v6]
            )

            """,
            "Sources/Gate/Gate.swift": "@_exported public import Gate_Types\n",
            "Sources/Gate Types/Gate.swift": "public enum Gate {}\n",
        ]

        static let generated = """
            extension Gate {
                public struct Input { public init(id: Int) {} }
            }

            extension Gate.Input {
                public enum Variables { public static var coder: Int { 0 } }
            }

            """

        static func root() -> Swift.String { "/tmp/rule-allocations-run-\(Swift.UInt.random(in: 0...Swift.UInt.max))" }

        @Test
        func `a target a product exports is counted, and a folder of counts that no product reaches is named`() throws {
            let root = Self.root()
            defer { Fleet.Application.Sweep.remove(root) }
            try Self.place(
                [
                    "Package.swift": Self.manifest, "Sources/Gate/Gate.swift": Self.gate,
                    "Sources/Gate Contracts 1/Contract.swift": Self.contracts, "Tests/Allocations/Gate/Written.swift": Self.written,
                    "Tests/Allocations/Gate Hidden/Written.swift": Self.written, "Tests/Allocations/Values.swift": "",
                ],
                in: root
            )
            let (source, countings) = try Fleet.Application.Allocations(count: true, path: root).gathered()
            #expect(countings.map(\.library.target) == ["Gate", "Gate Contracts 1"])
            #expect(countings.map { "\($0.library.product)" } == ["Gate", "Gate"])
            #expect(source.unread == ["the counted calls in Tests/Allocations/Gate Hidden are not run: no product reaches a target named Gate Hidden"])
        }

        @Test
        func `a hand-written count of a call takes the place of the tool's own`() {
            var counting = Fleet.Application.Allocations.Counting(
                library: .init(product: "Gate", target: "Gate", path: "Sources/Gate"),
                declarations: Source::Source.Swift.declarations(in: Self.contracts),
                types: Source::Source.Swift.types(in: Self.contracts),
                written: [],
                recorded: []
            )
            let test = counting.plan.calls.first { $0.declaration == "Contract.signed()" }?.test ?? ""
            counting.take(counted: [test: 0, "Contract.signed()": 3], expected: ["Contract.signed()": 3])
            #expect(counting.results.count { $0.call == "Contract.signed()" } == 1)
        }

        @Test
        func `a line of a refused call is valid JSON`() throws {
            let line = Fleet.Application.Allocations.line(target: "Gate", declaration: "Gate.kept()", reason: "refused", message: "a \u{1B}[0m \u{07}")
            #expect(!line.unicodeScalars.contains { $0.value < 0x20 })
            _ = try JSON.parse(line)
        }

        @Test(.timeLimit(.minutes(30)), .bug("https://github.com/rule-codes/Issues/issues/448"))
        func `a count with a call that crashes and one that hangs ends, names both and counts the rest`() async throws {
            let root = Self.root()
            defer { Fleet.Application.Sweep.remove(root) }
            let build = try #require(Fleet.Application.Allocations.Built.directory)
            let (checkout, scratch) = try await Self.committed(
                [
                    "Package.swift": Self.manifest, "Sources/Gate/Gate.swift": Self.gate,
                    "Sources/Gate Contracts 1/Contract.swift": Self.contracts, "Tests/Allocations/Gate/Written.swift": Self.written,
                ],
                under: root,
                building: build
            )

            let command = Fleet.Application.Allocations(build: build, count: true, path: checkout, limit: 2)
            var (source, countings) = try command.gathered()
            let settled = try await command.settled(&countings, source: &source, scratch: scratch)
            guard case .ran = settled else {
                Issue.record("the count run did not run to its end: \(settled)")
                return
            }
            let uncounted = countings.flatMap(\.uncounted)
            let results = countings.flatMap(\.results).map(\.call)
            let failures = countings.flatMap(\.failures)
            #expect(uncounted.contains { $0.declaration == "Gate.fall(_:)" && $0.reason == Source::Source.Swift.Plan.Refusal.stopped }, "\(uncounted)")
            #expect(results.contains("Contract.init()") && results.contains("Contract.signed()"), "\(results)")
            #expect(failures.contains("the hand-written counted call \"Contract.signed() falls\" stopped the run"), "\(failures)")
            #expect(failures.contains("the hand-written counted call \"Gate.kept() waits before it is counted\" timed out"), "\(failures)")
        }

        @Test(.timeLimit(.minutes(30)), .bug("https://github.com/rule-codes/Issues/issues/448"))
        func `a count run of a package with a call that blocks until stopped ends, and reports that call as timed out`() async throws {
            let root = Self.root()
            defer { Fleet.Application.Sweep.remove(root) }
            let build = try #require(Fleet.Application.Allocations.Built.directory)
            let (checkout, scratch) = try await Self.committed(
                ["Package.swift": Self.single, "Sources/Gate/Gate.swift": Self.blocking],
                under: root,
                building: build
            )

            let command = Fleet.Application.Allocations(build: build, count: true, path: checkout, limit: 5)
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

        @Test(.timeLimit(.minutes(30)), .bug("https://github.com/rule-codes/Issues/issues/448"))
        func `what the first instantiation of a generic call allocates is not counted`() async throws {
            let root = Self.root()
            defer { Fleet.Application.Sweep.remove(root) }
            let build = try #require(Fleet.Application.Allocations.Built.directory)
            let (checkout, scratch) = try await Self.committed(Self.parts, under: root, building: build)
            let command = Fleet.Application.Allocations(build: build, count: true, path: checkout)
            var (source, countings) = try command.gathered()
            let settled = try await command.settled(&countings, source: &source, scratch: scratch)
            guard case .ran = settled else {
                Issue.record("the count run did not run to its end: \(settled)")
                return
            }
            let results = countings.flatMap(\.results)
            #expect(results.filter { $0.call == "Parts.makeIterator()" }.map(\.count) == [0])
        }

        static let overloaded = """
            public struct Users {
                public struct Item { public init() {} }
                public struct Step { public init() {} }
                public init() {}
                public func callAsFunction(_ username: String) -> Item { Item() }
                public func callAsFunction(_ userId: String) -> Step { Step() }
            }

            """

        @Test(.timeLimit(.minutes(30)), .bug("https://github.com/rule-codes/Issues/issues/448"))
        func `two calls that differ only by their result are both counted`() async throws {
            let root = Self.root()
            defer { Fleet.Application.Sweep.remove(root) }
            let build = try #require(Fleet.Application.Allocations.Built.directory)
            let (checkout, scratch) = try await Self.committed(
                ["Package.swift": Self.manifest, "Sources/Gate/Gate.swift": Self.overloaded, "Sources/Gate Contracts 1/Contract.swift": Self.contracts],
                under: root,
                building: build
            )
            let command = Fleet.Application.Allocations(build: build, count: true, path: checkout)
            var (source, countings) = try command.gathered()
            let settled = try await command.settled(&countings, source: &source, scratch: scratch)
            guard case .ran = settled else {
                Issue.record("the count run did not run to its end: \(settled)")
                return
            }
            let results = countings.flatMap(\.results).map(\.call).filter { $0.hasPrefix("Users.callAsFunction") }
            #expect(
                results.sorted() == ["Users.callAsFunction(_: String) -> Item", "Users.callAsFunction(_: String) -> Step"],
                "\(countings.flatMap(\.uncounted))"
            )
        }

        @Test(.timeLimit(.minutes(30)), .bug("https://github.com/rule-codes/Issues/issues/448"))
        func `a type generated into a Types module since the pushed head is counted, without a checkout given`() async throws {
            let root = Self.root()
            defer { Fleet.Application.Sweep.remove(root) }
            let build = try #require(Fleet.Application.Allocations.Built.directory)
            let (checkout, _) = try await Self.committed(Self.typed, under: root, building: build)
            try Self.place(
                [
                    ".swiftpm/configuration/mirrors.json": """
                    {"object":[{"original":"https://github.com/rule-codes/gate","mirror":"\(checkout)"}],"version":1}
                    """,
                    "Sources/Gate Types/Generated/Gate.Types.swift": Self.generated,
                ],
                in: checkout
            )

            await #expect(processExitsWith: .success) { [checkout = checkout as Swift.String, build = build as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    #if os(Windows)
                        try #require(unsafe _chdir(checkout) == 0)
                    #else
                        try #require(unsafe chdir(checkout) == 0)
                    #endif
                    let command = Fleet.Application.Allocations(build: build, count: true)
                    let scratch = "\(build)/allocations"
                    var (source, countings) = try command.gathered()
                    let settled = try await command.settled(&countings, source: &source, scratch: scratch)
                    guard case .ran = settled else {
                        Issue.record("the count run did not run to its end: \(settled)")
                        return
                    }
                    let results = countings.flatMap(\.results)
                    #expect(results.map(\.call).sorted() == ["Gate.Input.Variables.coder", "Gate.Input.init(id:)"], "\(countings.flatMap(\.uncounted))")
                    #expect(results.map(\.count) == [0, 0])
                    let revision = try await Fleet.Application.Allocations.revision(of: source, scratch: scratch)
                    #expect(revision?.uncommitted == true)

                    Fleet.Application.Sweep.remove("\(checkout)/Sources/Gate Types/Generated")
                    var (again, recounted) = try command.gathered()
                    _ = try await command.settled(&recounted, source: &again, scratch: scratch)
                    #expect(again.edited == nil)
                    #expect(try !Fleet.Application.Allocations.isEdited("gate", scratch: scratch))
                }
            }
        }
    }
#endif
