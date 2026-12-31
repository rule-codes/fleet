#if Command
    import Cardinal
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Traps.Log Tests` {
        typealias Log = Fleet.Application.Traps.Log

        static func call(_ target: Swift.String, _ words: Swift.String = "") -> Swift.String {
            "    builtin-SwiftDriver -- swiftc -module-name \(target) @/b/out/Intermediates.noindex/kit.build/Debug-linux/\(target)-t.build/Objects/\(target).SwiftFileList \(words) -c"
        }

        static func graph(_ targets: [(Swift.String, [Swift.String])]) -> Swift.String {
            targets.map { name, lower in
                "info: Target '\(name)' in project 'kit'\(lower.isEmpty ? " (no dependencies)" : "")"
                    + lower.map { "\ninfo: ➜ Explicit dependency on target '\($0)' in project 'kit'" }.joined()
            }.joined(separator: "\n") + "\n"
        }

        static let whole = graph([("Top", ["A", "Z"]), ("A", ["Z"]), ("Z", []), ("Old", [])]) + ["Old", "Top", "Z", "A"].map { call($0) }.joined(separator: "\n")

        @Test func `the modules come in the order of their dependencies, however the build came to them`() {
            #expect(Log(Self.whole).isWhole)
            #expect(Log(Self.whole).invocations.map(\.module) == ["Z", "A", "Old", "Top"])
            #expect(Log(Log(Self.whole).text).invocations.map(\.module) == ["Z", "A", "Old", "Top"])
        }

        @Test func `a later build replaces the calls it made again, and one of a target that is gone goes`() {
            let later = Log(Self.graph([("Top", ["A", "Z"]), ("A", ["Z"]), ("Z", [])]) + Self.call("A", "-DNEW"))
            let merged = later.merged(onto: Log(Self.whole))
            #expect(merged.isWhole)
            #expect(merged.invocations.map(\.module) == ["Z", "A", "Top"])
            #expect(merged.invocations.map { $0.program.contains("-DNEW") } == [false, true, false])
            #expect(Log("error: no manifest").merged(onto: Log(Self.whole)).invocations.map(\.module) == ["Z", "A", "Old", "Top"])
        }

        @Test func `a log without the graph, or with a call outside it, is not gone on from`() {
            let calls = Log(["B", "A"].map { Self.call($0) }.joined(separator: "\n"))
            #expect(!calls.isWhole)
            #expect(calls.invocations.map(\.module) == ["B", "A"])
            #expect(!Log(Self.graph([("A", [])]) + Self.call("B")).isWhole)
            #expect(!Log(Self.graph([("A", [])]) + "builtin-SwiftDriver -- swiftc -module-name A").isWhole)
        }

        @Test func `a target is read from the place of its file list`() {
            #expect(Log.Target(list: "/b/Intermediates.noindex/kit.build/Debug/rule-p.build/x/rule.SwiftFileList")?.spelled == "'rule-product' in project 'kit'")
            for path in ["/b/kit.build/Debug/A-t.build/A", "/b/Intermediates.noindex/kit/Debug/A-t.build/A", "/b/Intermediates.noindex/kit.build/Debug/A.build/A", "/Intermediates.noindex/kit.build"] {
                #expect(Log.Target(list: path) == nil, "\(path)")
            }
        }

        @Test func `as many modules are dumped at once as the processors and the free memory allow`() {
            typealias Traps = Fleet.Application.Traps
            #expect(Traps.free(meminfo: "MemTotal: 64000000 kB\nMemAvailable:   40000000 kB\n") == 40_000_000)
            #expect(Traps.free(meminfo: "") == nil)
            #expect([40_000_000, 3_000_000, 100, nil].map { Traps.jobs(free: $0, processors: 4) } == [4, 2, 1, 1])
        }

        #if os(Linux)
            @Test(.hang)
            func `the free memory of this machine is read`() async throws {
                let read = try await Fleet.Application.Sweep.Lint.run(["cat", "/proc/meminfo"]).out
                #expect(try #require(Fleet.Application.Traps.free(meminfo: read)) > 0)
            }
        #endif

        @Test func `the file of a syntax tree is read from its text`() {
            typealias Invocation = Fleet.Application.Traps.Invocation
            #expect(Invocation.file(of: #"{"_kind":"source_file","filename":"/a/b \"c\"/d.swift","items":[]}"#) == #"/a/b "c"/d.swift"#)
            #expect(Invocation.file(of: #"{"_kind":"source_file"}"#) == nil)
            #expect(Invocation.file(of: #"{"filename":"a"#) == nil)
        }
    }
#endif

#if Command && !os(Windows)
    extension `Fleet.Application.Traps.Log Tests` {
        @Test func `a line that quotes no target names none`() {
            for line in ["info: Target kit", "info: Target '"] { #expect(Log.Target(quoted: line[...]) == nil, "\(line)") }
        }

        @Test func `a target that is named only as a dependency has nothing beneath it`() {
            let log = Log(Self.graph([("Top", ["Lost"]), ("Z", [])]) + Self.call("Top") + "\n" + Self.call("Z"))
            let top = Log.Target(spelled: "'Top' in project 'kit'")
            let lost = Log.Target(spelled: "'Lost' in project 'kit'")
            #expect(log.isWhole)
            #expect(log.invocations.map(\.module) == ["Top", "Z"])
            #expect(log.below(top) == [lost])
            #expect(log.below(lost) == [])
            #expect(log.reached(from: ["Top"]).invocations.map(\.module) == ["Top"])
        }

        @Test func `a call of no target is kept among those reached, and is not taken over into a later build`() {
            let loose = "builtin-SwiftDriver -- swiftc -module-name Loose"
            let graph = Self.graph([("A", [])])
            let kept = Log(graph + Self.call("A") + "\n" + loose)
            #expect(kept.reached(from: ["A"]).calls.map(\.invocation.module) == ["A", "Loose"])
            #expect(Log(graph + Self.call("A")).merged(onto: Log(graph + loose)).calls.map(\.invocation.module) == ["A"])
        }
    }
#endif
