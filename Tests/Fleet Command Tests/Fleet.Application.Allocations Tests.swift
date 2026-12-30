#if Command
    import Tagged
    import Git
    import Fleet
    import Fleet_Counted
    import Fleet_Reason
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Allocations Tests` {
        static let library = Fleet.Counted.Manifest.Library(product: "Kit", target: "Kit", path: "Sources/Kit")

        static func counting(_ source: Swift.String, recorded: Swift.Set<Swift.String>) -> Fleet.Application.Allocations.Counting {
            .init(
                library: library,
                declarations: Fleet.Counted.declarations(in: source),
                types: Fleet.Counted.types(in: source),
                written: ["Tests/Allocations/Kit/Picker.swift"],
                recorded: recorded
            )
        }

        @Test
        func `a hand-written record in plain form for init(selected:) replaces the generated call`() {
            let source = """
                public struct Picker {
                    public init(selected: Int) {}
                }
                """
            let generated = Self.counting(source, recorded: [])
            #expect(generated.plan.calls.map(\.declaration) == ["Picker.init(selected:)"])
            var counting = Self.counting(source, recorded: ["`Picker`.init(selected:)"])
            #expect(counting.plan.calls.isEmpty)
            #expect(counting.byHand == ["Picker.init(selected:)"])
            counting.take(counted: ["`Picker`.init(selected:)": 0], expected: ["`Picker`.init(selected:)": 0])
            #expect(counting.results.map(\.call) == ["Picker.init(selected:)"])
            #expect(counting.results.map(\.byHand) == [true])
            #expect(counting.uncounted.isEmpty)
        }

        @Test
        func `a chain method is judged against the count its run gave for the call it forwards to`() throws {
            var counting = Self.counting(
                """
                public struct API: Sendable {}
                extension API: HTTP.Interface {}
                public struct Path: Sendable {
                    package let contract: API
                    public init(_ api: API) { contract = api }
                    public func list() async throws(Failure) -> Reply { try await self.contract.list() }
                }
                public struct Failure: Error {}
                public struct Reply: Sendable {}
                """,
                recorded: []
            )
            let list = try #require(counting.plan.calls.first { $0.declaration == "Path.list()" })
            #expect(list.forwarded != nil)
            counting.take(counted: [list.test: 7], expected: [list.test: 7])
            #expect(counting.results.map(\.expected) == [7])
        }

        @Test
        func `a chain whose conformance names the module of the interface is counted`() throws {
            let counting = Self.counting(
                """
                public struct API: Sendable {}
                extension API: HTTP::HTTP.Interface {}
                public struct Path: Sendable {
                    package let contract: API
                    public init(_ api: API) { contract = api }
                    public func list() async throws(Failure) -> Reply { try await self.contract.list() }
                }
                public struct Failure: Error {}
                public struct Reply: Sendable {}
                """,
                recorded: []
            )
            #expect(counting.plan.refusals.map(\.declaration) == [])
            let list = try #require(counting.plan.calls.first { $0.declaration == "Path.list()" })
            #expect(list.forwarded != nil)
        }

        @Test(arguments: ["HTTP.Body.Multipart.File", "HTTP::HTTP.Body.Multipart.File"])
        func `a call that takes a file to upload is given one`(type: Swift.String) throws {
            let counting = Self.counting(
                """
                public struct Path: Sendable {
                    public init() {}
                    public func create(file: \(type), others: [\(type)], named: [String: \(type)]) {}
                }
                """,
                recorded: []
            )
            #expect(counting.plan.refusals.map(\.declaration) == [])
            #expect(counting.plan.values.contains { $0.expression.hasPrefix("\(type)(name: ") })
            #expect(counting.plan.imports.contains("HTTP_Router_Multipart"))
        }

        @Test
        func `two overloads of one name give two entries`() {
            let source = """
                public struct Picker {
                    public init(selected: Int) {}
                    public init(selected: Bool) {}
                }
                """
            var counting = Self.counting(source, recorded: ["Picker.init(selected: Swift.Bool)"])
            let calls = counting.plan.calls
            #expect(calls.map(\.declaration) == ["Picker.init(selected: Int)"])
            var counted = ["Picker.init(selected: Swift.Bool)": 0]
            for call in calls { counted[call.test] = 0 }
            counting.take(counted: counted, expected: [:])
            #expect(counting.results.map(\.call).sorted() == ["Picker.init(selected: Bool)", "Picker.init(selected: Int)"])
            #expect(counting.uncounted.isEmpty)
        }

        @Test
        func `a count is red with a call over or a declaration neither counted nor explained`() {
            var tally = Fleet.Application.Allocations.Tally()
            #expect(tally.verdict(.ran) == "empty")
            tally.counted = 3
            #expect(tally.verdict(.ran) == "green")
            tally.take(uncounted: "no value for a parameter of type Kit.Handle", recorded: false)
            #expect(tally.verdict(.ran) == "red")
            #expect(tally.summary(.ran, package: "kit", revision: nil).contains("1 public declarations not counted without a recorded reason"))
            var failing = Fleet.Application.Allocations.Tally()
            failing.counted = 3
            failing.take(uncounted: "its call printed no count", recorded: false)
            #expect(failing.verdict(.ran) == "red")
            var over = Fleet.Application.Allocations.Tally()
            over.counted = 3
            over.over = 1
            #expect(over.verdict(.ran) == "red")
            #expect(over.verdict(.stopped("the hand-written counted call \"a\" stopped the run")) == "red")
        }

        @Test
        func `a declaration with a recorded reason is not held against the package`() throws {
            let job = try #require(Fleet::Fleet.Reason.Job(1))
            let counting = Self.counting("public enum Kit { public static func run(_ value: inout Int) {} }", recorded: [])
            let declaration = try #require(counting.uncounted.first).declaration
            let place = try #require(counting.places[declaration])
            func judged(at digest: Fleet::Fleet.Reason.Digest) -> Fleet::Fleet.Reason.Judged {
                let reason = Fleet::Fleet.Reason(
                    place: .init(name: place.name, digest: digest),
                    claim: .uncounted,
                    text: "it needs a device",
                    writer: job
                )
                return .init([reason], at: Swift.Set(counting.places.values))
            }
            #expect(judged(at: place.digest).reason(at: place) != nil)
            #expect(judged(at: "0000000000000000").reason(at: place) == nil)
            var tally = Fleet.Application.Allocations.Tally()
            tally.take(uncounted: "takes inout", recorded: true)
            #expect(tally.verdict(.ran) == "empty")
            tally.counted = 1
            #expect(tally.verdict(.ran) == "green")
        }

        @Test
        func `a change of a declaration's code ends the reason written for it`() throws {
            let before = Self.counting("public enum Kit { public static func run(_ value: inout Int) {} }", recorded: [])
            let after = Self.counting("public enum Kit { public static func run(_ value: inout Int) { value += 1 } }", recorded: [])
            let name = try #require(before.uncounted.first).declaration
            #expect(before.places[name]?.name == after.places[name]?.name)
            #expect(before.places[name]?.digest != after.places[name]?.digest)
        }

        @Test
        func `removing a hand-written counted call that was over leaves its declaration uncounted, and red`() {
            let source = "public enum Kit { public static func run(_ value: inout Int) {} }"
            var written = Self.counting(source, recorded: ["Kit.run(_:)"])
            written.take(counted: ["Kit.run(_:)": 9], expected: ["Kit.run(_:)": 0])
            #expect(written.uncounted.isEmpty)
            var tally = Fleet.Application.Allocations.Tally()
            tally.counted = 1
            tally.over = 1
            #expect(tally.verdict(.ran) == "red")
            let removed = Self.counting(source, recorded: [])
            #expect(removed.uncounted.map(\.declaration) == ["Kit.run(_:)"])
            var after = Fleet.Application.Allocations.Tally()
            after.counted = 1
            for missing in removed.uncounted { after.take(uncounted: missing.reason, recorded: false) }
            #expect(after.verdict(.ran) == "red")
        }

        @Test
        func `a hand-written file that does not compile makes the count red and names the error`() {
            var counting = Self.counting("public enum Kit { public static func size() -> Int { 0 } }", recorded: ["Kit.size()"])
            counting.broken = "Tests/Allocations/Kit/Size.swift:5:12: error: cannot find 'sise' in scope"
            #expect(counting.uncounted.map(\.reason) == ["its hand-written file does not compile"])
            var tally = Fleet.Application.Allocations.Tally()
            tally.counted = 3
            tally.unwritten = counting.failures
            #expect(tally.verdict(.ran) == "red")
            #expect(tally.unwritten.first?.contains("Size.swift:5:12: error: cannot find 'sise'") == true)
        }

        @Test
        func `a hand-written call that prints no count makes the count red and names the call`() {
            let counting = Self.counting("public enum Kit { public static func size() -> Int { 0 } }", recorded: ["Kit.size()"])
            #expect(counting.uncounted.map(\.reason) == ["its hand-written call printed no count"])
            #expect(counting.failures == ["the hand-written counted call for Kit.size() printed no count"])
            var tally = Fleet.Application.Allocations.Tally()
            tally.unwritten = counting.failures
            #expect(tally.verdict(.ran) == "red")
        }

        @Test
        func `a declaration without a hand-written call is no failure`() {
            let counting = Self.counting("public enum Kit { public static func run(_ value: inout Int) {} }", recorded: [])
            #expect(counting.failures.isEmpty)
            #expect(counting.uncounted.allSatisfy { Fleet::Fleet.Counted.Refusal.Cause(reason: $0.reason) != .written })
        }

        @Test
        func `the summary line of a count holds the counted commit`() {
            var tally = Fleet.Application.Allocations.Tally()
            tally.counted = 3
            let pushed = Fleet.Application.Allocations.Revision(commit: "3c905cd1", uncommitted: nil)
            #expect(tally.summary(.ran, package: "kit", revision: pushed).hasSuffix("; kit at 3c905cd1"))
            let local = Fleet.Application.Allocations.Revision(commit: "3c905cd1", uncommitted: true)
            #expect(tally.summary(.ran, package: "kit", revision: local).hasSuffix("; kit at 3c905cd1 with uncommitted changes"))
            let line = Fleet.Application.Allocations.line(
                target: "Kit",
                call: "Picker.init(selected:)",
                count: 0,
                expected: 0,
                byHand: false,
                revision: local
            )
            #expect(line.contains("\"commit\":\"3c905cd1\""))
            #expect(line.contains("\"uncommitted\":true"))
        }

        @Test
        func `the pushed head is read from the scratch package's pin`() {
            let resolved = """
                {"pins": [
                  {"identity": "benchmark", "kind": "remoteSourceControl", "state": {"branch": "main", "revision": "aaa"}},
                  {"identity": "kit", "kind": "remoteSourceControl", "state": {"branch": "main", "revision": "bbb"}}
                ], "version": 3}
                """
            #expect(Fleet.Application.Allocations.Revision.pinned(resolved, identity: "kit")?.commit == "bbb")
            #expect(Fleet.Application.Allocations.Revision.pinned(resolved, identity: "form") == nil)
        }
    }

    extension `Fleet.Application.Allocations Tests` {
        @Test
        func `a module that an own target passes on is learned through that target`() {
            let targets = [
                "Kit": ["public import Kit_Core\n"],
                "Kit Core": ["@_exported public import Lower\nimport Hidden\n"],
                "Kit Other": ["public import Unreached\n"],
            ]

            let shown = Fleet.Application.Allocations.shown(by: targets)

            #expect(Fleet.Application.Allocations.passed(through: ["Kit_Core"], among: shown) == ["Lower"])
            #expect(Fleet.Application.Allocations.passed(through: ["Kit"], among: shown) == ["Lower"])
        }
    }
#endif
