#if Command
    import Git
    import JSON
    import Fleet
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Fork

    @Suite(.instance) struct `Fleet.Fork.Own Tests` {
        typealias Own = Fleet.Fork.Own

        static let fork = """
            @_exported import Clocks_Primitives
            import Foundation

            public typealias Clock = Clocks_Primitives.Clock

            extension Clock {
                /// Sleeps for the duration.
                public func sleep(for duration: Duration) async throws {
                    try await base.sleep(for: duration)
                }

                public var now: Instant { base.now }

                public static var immediate: Self { Self(base: .immediate) }
            }

            public func measure(_ body: () -> Void) -> Duration {
                let start = now()
                body()
                return now() - start
            }
            """

        @Test func `a typealias, a re-export and a forwarder count as nothing`() {
            let own = Own(files: [(path: "Sources/Clocks/Clock.swift", text: Self.fork)])
            #expect(own.declarations.map(\.name) == ["func measure"])
        }

        @Test func `a function with a body of its own counts with its lines`() {
            let own = Own(files: [(path: "Sources/Clocks/Clock.swift", text: Self.fork)])
            #expect(own.declarations == [.init(path: "Sources/Clocks/Clock.swift", line: 17, name: "func measure", lines: 5)])
            #expect(own.lines == 5)
        }

        @Test func `a type counts its header and its closing brace, and its members are walked`() {
            let text = """
                public struct Box {
                    public var value: Int
                    public typealias Value = Int
                    public init(value: Int) { self.init(raw: value) }
                }
                """
            let own = Own(files: [(path: "Box.swift", text: text)])
            #expect(own.declarations.map(\.name) == ["struct Box", "var Box.value"])
            #expect(own.declarations.map(\.lines) == [2, 1])
        }

        @Test func `a forwarder with two calls or a closure counts`() {
            let text = """
                func a() -> Int { f(g()) }
                func b() -> [Int] { xs.map { $0 } }
                func c() -> Int { x + y }
                var d: Int { get { base.d } set { base.d = newValue } }
                """
            let own = Own(files: [(path: "A.swift", text: text)])
            #expect(own.declarations.map(\.name) == ["func a", "func b", "func c"])
        }

        @Test func `a declaration under a condition is walked`() {
            let text = """
                #if os(Linux)
                public func a() { print(1); print(2) }
                #endif
                """
            let own = Own(files: [(path: "A.swift", text: text)])
            #expect(own.declarations.map(\.name) == ["func a"])
        }

        @Test func `the JSON line holds both counts`() {
            let subject = Fleet.Fork.Oracle.Subject(
                repository: .init(owner: "rule-forks", name: "x"),
                revision: Git.Object.ID(rawValue: "abc0000000000000000000000000000000000000")!,
                upstream: "https://github.com/o/x",
                matches: "1.0.0"
            )
            let fork = Own(files: [(path: "A.swift", text: Self.fork)])
            let upstream = Own(files: [(path: "A.swift", text: "func a() { print(1); print(2) }\nlet b = 1 + 2\n")])
            let line = Own.json(fork: fork, upstream: upstream, of: subject).serialize()
            #expect(line.contains("\"declarations\":1"))
            #expect(line.contains("\"upstreamDeclarations\":2"))
            #expect(line.contains("\"upstreamLines\":2"))
        }

        @Test func `the lint's measure line counts the fork's own declarations and lines`() {
            let own = Own(files: [(path: "Sources/Clocks/Clock.swift", text: Self.fork)])
            #expect(
                own.measure(of: "rule-forks/x@abc")
                    == "rule codes lint: rule-forks/x@abc: measure: the fork's own code is 1 declaration in 5 lines "
                    + "that are not a typealias, a re-export or a one-call forwarder"
            )
        }

        static func names(_ text: Swift.String) -> [Swift.String] {
            Own(files: [(path: "A.swift", text: text)]).declarations.map(\.name)
        }

        @Test func `a declaration is named by its kind, its scope and its own name`() {
            let text = """
                class A { subscript(a: Int) -> Int { a + 1 } deinit { stop(1 + 1) } init(a: Int) { b = a + 1 } }
                enum E { case one, two }
                actor F { let a = 1 + 1, b = 2 + 2 }
                protocol P { func p() }
                extension A.B { associatedtype T; #each(1, { 2 }) }
                macro m() = #externalMacro(module: "M", type: "T")
                operator +-
                precedencegroup G { }
                func f() { a(1 + 1) }
                """
            #expect(
                Self.names(text) == [
                    "class A", "subscript A.subscript", "deinit A.deinit", "init A.init", "enum E", "case E.one, two", "actor F", "let F.a, b", "protocol P",
                    "associatedtype A.B.T", "macro expansion A.B.#each", "macro m", "operator +-", "precedencegroup G", "func f",
                ]
            )
        }

        @Test func `an attribute without a declaration is counted as one`() {
            #expect(Self.names("struct A { @b }") == ["struct A", "declaration A"])
        }

        @Test func `a condition among the members of a type or an extension is walked, and one around an attribute is none`() {
            let text = """
                struct A {
                    #if a
                    func b() { c(1 + 1) }
                    #else
                    #endif
                    #if d
                    @e
                    #endif
                    func f() { c(1 + 1) }
                }
                """
            #expect(Self.names(text) == ["struct A", "func A.b", "func A.f"])
        }

        @Test func `a declaration that passes its call on is a forwarder in each form`() {
            let text = """
                func a() -> Int { return b() }
                func b() { return }
                subscript(a: Int) -> Int { b[a] }
                var c: Int { get { base.c } }
                var d = e
                let f = g(1)
                init(a: Int) { self.a = a }
                """
            #expect(Self.names(text) == [])
        }

        @Test(arguments: [
            "func a()", "init()", "subscript(a: Int) -> Int", "var a: Int", "var a: Int { get }", "func a() { let b = 1 }", "func a() { if b { c() } }",
            "func a() { while b { c() } }", "func a() { b(); c() }", "func a() { b(c()) }", "func a() { b(c) = d() }", "func a() { b(\"\\(c)\") }", "func a() { b(!c) }",
            "func a() { b(c as D) }", "func a() { b(c ? d : e) }", "func a() { b = c + d }", "var a = b { c }", "var a: Int { b + c }", "func a() { #b(c()) }",
        ])
        func `a declaration without a body, or that does more than pass one call on, counts`(text: Swift.String) {
            #expect(Self.names(text).count == 1)
        }

        @Test func `a type on one line has no line for its brace, and a longer one counts its header`() {
            let own = Own(files: [(path: "A.swift", text: "struct A {}\nstruct B\n: C\n{\n}")])
            #expect(own.declarations.map(\.lines) == [1, 4])
        }

        @Test func `files are read in the order of their paths, and one without a path is none`() {
            let text = "func a() { b(1 + 1) }"
            let own = Own(files: [(path: "B.swift", text: text), (path: "", text: text), (path: "A.swift", text: text)])
            #expect(own.declarations.map(\.path) == ["A.swift", "B.swift"])
            #expect(own.measure(of: "x").contains("is 2 declarations in 2 lines that"))
            #expect(Self.names(text).count == 1 && Own(files: [(path: "A.swift", text: text)]).measure(of: "x").contains("is 1 declaration in 1 line that"))
            #expect(Own(declarations: []).measure(of: "x").contains("is 0 declarations in 0 lines that"))
        }

        @Test func `the report lists each declaration and closes with both counts`() {
            let subject = Fleet.Fork.Oracle.Subject(
                repository: .init(owner: "rule-forks", name: "x"),
                revision: Git.Object.ID(rawValue: "abc0000000000000000000000000000000000000")!,
                upstream: "https://github.com/o/x",
                matches: "1.0.0"
            )
            let fork = Own(declarations: [
                .init(path: "A.swift", line: 3, name: "func a", lines: 1), .init(path: "B.swift", line: 4, name: "func b", lines: 2),
            ])
            #expect(
                Own.report(fork: fork, upstream: Own(declarations: []), of: subject) == """
                    rule-forks/x: A.swift:3: func a, 1 line
                    rule-forks/x: B.swift:4: func b, 2 lines
                    rule-forks/x@abc000000000: 2 declarations of its own in 3 lines; https://github.com/o/x 1.0.0: 0 declarations in 0 lines
                    """
            )
            #expect(Own.line(unmeasured: "x", reason: "no manifest") == "rule codes fork own: x: not measured: no manifest")
        }
    }
#endif
