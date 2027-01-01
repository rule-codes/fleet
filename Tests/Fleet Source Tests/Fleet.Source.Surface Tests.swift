#if Command
    import Byte
    import File_System
    import Git
    import Fleet
    import Testing

    @testable import Fleet_Source

    @Suite(.tested) struct `Fleet.Source.Surface Tests` {
        static func passes(
            _ rule: Swift.String,
            at word: Swift.String,
            in fork: Swift.String,
            from upstream: Swift.String,
            path: Git.Path = "Sources/Kit/Fork.swift"
        ) -> Swift.Bool {
            guard let found = fork.firstRange(of: word) else { return false }
            let before = fork[..<found.lowerBound]
            let start = before.lastIndex(of: "\n").map { before.index(after: $0) } ?? before.startIndex
            return Fleet.Source.Surface.Page(path: path, text: fork).passes(
                rule: rule,
                line: before.count { $0 == "\n" } + 1,
                column: before[start...].utf8.count + 1,
                in: Fleet.Source.Surface.upstream(of: [(path: "Sources/Kit/Kit.swift", text: upstream)])
            )
        }

        @Test func `a file belongs to the target of the deepest stated folder that holds it`() {
            let folders = ["": "Root", "Kit/Code": "Kit"]
            #expect(Fleet.Source.Surface.target(of: "Kit/Code/A.swift", in: folders) == "Kit")
            #expect(Fleet.Source.Surface.target(of: "Kit/Other.swift", in: folders) == "Root")
            #expect(Fleet.Source.Surface.target(of: "Sources/Kit/A.swift", in: ["Kit/Code": "Kit"]) == nil)
            #expect(Fleet.Source.Surface.target(of: "Sources/Kit/A.swift") == "Kit")
            let upstream = Fleet.Source.Surface.upstream(of: [(path: "Kit/Code/A.swift", text: "import Foundation\n")], in: folders)
            #expect(upstream.targets == ["Kit"] && upstream.imports == ["Kit": ["Foundation"]])
        }

        @Test(arguments: [
            ("public struct A { public subscript(i: Int) -> Int { get throws { 0 } } }", "Int)"),
            ("public struct A { public subscript(i: Int) -> Int { get throws { 0 } } }", "Int {"),
            ("public struct A { public subscript(i: Int) -> Int { get throws { 0 } } }", "throws"),
            ("public struct A { public subscript<T>(i: Int) -> T where T: Sendable { i } }", "T>"),
            ("public struct A { public subscript<T>(i: Int) -> T where T: Sendable { i } }", "T: Sendable"),
            ("public enum A { case a(Int), b }", "Int"),
            ("public enum A { indirect case a(Int) }", "Int"),
            ("public typealias A<T> = [T] where T: Sendable", "T>"),
            ("public typealias A<T> = [T] where T: Sendable", "[T]"),
            ("public typealias A<T> = [T] where T: Sendable", "T: Sendable"),
            ("public struct A<T>: B where T: Sendable {}", "T>"),
            ("public struct A<T>: B where T: Sendable {}", "B"),
            ("public struct A<T>: B where T: Sendable {}", "T: Sendable"),
            ("public func a<T>(_ t: T...) async throws -> T where T: Sendable {}", "T>"),
            ("public func a<T>(_ t: T...) async throws -> T where T: Sendable {}", "T..."),
            ("public func a<T>(_ t: T...) async throws -> T where T: Sendable {}", "throws"),
            ("public func a<T>(_ t: T...) async throws -> T where T: Sendable {}", "T where"),
            ("public func a<T>(_ t: T...) async throws -> T where T: Sendable {}", "T: Sendable"),
            ("public struct A { public init?<T>(a: Int, _ t: T) where T: Sendable {} }", "Int"),
            ("public struct A { public init?<T>(a: Int, _ t: T) where T: Sendable {} }", "T: Sendable"),
            ("public protocol A { var a: Int { get async throws } }", "Int"),
            ("public protocol A { var a: Int { get async throws } }", "async"),
            ("open class A { open var a: Int { get { 1 } set {} } }", "Int"),
            ("public extension A where B: Sendable { func a() {} }", "B: Sendable"),
            ("public struct A {\n#if X\npublic func a(_ i: Int) {}\n#else\npublic func b(_ s: String) {}\n#endif\n}", "Int"),
            ("public struct A {\n#if X\npublic func a(_ i: Int) {}\n#else\npublic func b(_ s: String) {}\n#endif\n}", "String"),
            ("#if X\npublic func a(_ i: Int) {}\n#endif", "Int"),
        ])
        func `each part of a public signature passes where the upstream has the same`(text: Swift.String, word: Swift.String) {
            #expect(Self.passes("int public parameter", at: word, in: text, from: text))
            #expect(!Self.passes("int public parameter", at: word, in: text, from: "public struct Other {}"))
        }

        @Test(arguments: [
            ("public struct A { subscript(i: Int) -> Int { 0 } }", "public struct A { public subscript(i: Int) -> Int { get throws { 0 } } }", "Int)"),
            ("public struct A { public subscript(i: Int) -> Int { 0 } }", "public struct A { public subscript(i: Int) -> Int { get throws { 0 } } }", "Int)"),
            ("public enum A { case a(Int) }", "public enum A { case a(String) }", "Int"),
            ("public enum A { case a(Int) }", "public enum A { case b(Int) }", "Int"),
            ("public typealias A = Int", "public typealias A = String", "Int"),
            ("public func a(_ i: Int) {}", "public func a(_ i: Int...) {}", "Int"),
            ("public func a(_ i: Int) {}", "public func a<T>(_ i: Int) {}", "Int"),
            ("public func a(_ i: Int) {}", "public func a(_ i: Int) async {}", "Int"),
            ("public func a(_ i: Int) {}", "public func a(_ i: Int) -> Int {}", "Int"),
            ("public func a(_ i: Int) {}", "public func a(i: Int) {}", "Int"),
            ("public func a(_ i: Int, b: Int) {}", "public func a(_ i: Int) {}", "Int"),
            ("public struct A { public init(a: Int) {} }", "public struct A { public init?(a: Int) {} }", "Int"),
            ("public struct A { public private(set) var a: Int }", "public struct A { public var a: String }", "Int"),
            ("private extension A { public func a(_ i: Int) {} }", "extension A { public func a(_ i: Int) {} }", "Int"),
            ("public struct A { public func a(_ i: Int) {} }", "public struct A { package func a(_ i: Int) {} }", "Int"),
            ("public protocol A { func a(_ i: Int) }", "protocol A { func a(_ i: Int) }", "Int"),
            ("public func a(_ f: @escaping () -> Void?) {}", "public func a(_ f: (@escaping () -> Void)?) {}", "Void"),
            ("public func a(_ f: (b: Int)) {}", "public func a(_ f: Int) {}", "Int"),
        ])
        func `a signature that differs from the upstream's is found`(fork: Swift.String, upstream: Swift.String, word: Swift.String) {
            #expect(!Self.passes("int public parameter", at: word, in: fork, from: upstream))
        }

        @Test(arguments: [
            ("public func a(_ f: ((Int))) {}", "public func a(_ f: Int) {}", "Int"),
            ("public func a(_ f: Swift.Int) {}", "public func a(_ f: Foundation::Int) {}", "Int"),
            ("public func a(_ f: any P) {}", "public func a(_ f: sending P) {}", "P"),
            ("public func a(_ f: @Sendable () -> Void) {}", "public func a(_ f: () -> Void) {}", "Void"),
            ("public struct A { public private(set) var a: Int }", "public struct A { public var a: Int }", "Int"),
            ("extension A.B { public func a(_ i: A.C, _ j: B, _ k: A.B.D) {} }", "extension A.B { public func a(_ i: C, _ j: Self, _ k: Self.D) {} }", "A.C"),
            ("extension A.B.C { public func a(_ i: A.B.D, _ j: A.E) {} }", "extension A.B.C { public func a(_ i: D, _ j: E) {} }", "A.B.D"),
        ])
        func `another spelling of the same signature passes`(fork: Swift.String, upstream: Swift.String, word: Swift.String) {
            #expect(Self.passes("int public parameter", at: word, in: fork, from: upstream))
        }

        @Test func `an attribute in a signature is the fork's own`() {
            let text = "public func a(_ f: @Own(1) () -> Void) {}"
            #expect(!Self.passes("int public parameter", at: "@Own", in: text, from: text))
            #expect(!Self.passes("int public parameter", at: "1", in: text, from: text))
            #expect(Self.passes("int public parameter", at: "Void", in: text, from: text))
        }

        @Test(arguments: [
            ("@available(macOS 10, *) public func a(_ i: Int) {}", false),
            ("@available(*, deprecated) public func a(_ i: Int) {}", false),
            ("@available(*, unavailable, renamed: \"b\") public func a(_ i: Int) {}", false),
            ("@available(*, deprecated, renamed: \"b\", message: \"rewrite: b\") public func a(_ i: Int) {}", false),
            ("@available(*, deprecated, renamed: \"b\", message: \"use b\") public func a(_ i: Int) {}", true),
            ("@available(macOS, deprecated: 10, renamed: \"b\") public func a(_ i: Int) {}", false),
            ("@objc(renamed) public func a(_ i: Int) {}", false),
            ("#if X\n@inlinable\n#endif\npublic func a(_ i: Int) {}", false),
        ])
        func `an old name is one that is deprecated and renamed`(text: Swift.String, isKept: Swift.Bool) {
            let upstream = Fleet.Source.Surface.upstream(of: [(path: "Sources/Kit/Kit.swift", text: text)])
            #expect(upstream.renamed.isEmpty == !isKept)
        }

        @Test func `a declaration without modifiers and an empty condition are read over`() {
            let text = """
                #sourceLocation(file: "a", line: 1)
                #sourceLocation()
                infix operator +++
                public struct A {
                #if X
                #endif
                    deinit {}
                    public func a(_ i: Int) {}
                }
                """
            #expect(Self.passes("int public parameter", at: "Int", in: text, from: text))
        }

        @Test func `an upstream is read by target, and a file outside a target gives no target`() {
            let upstream = Fleet.Source.Surface.upstream(
                of: [
                    (path: "Sources/Kit/A.swift", text: "import A\nimport struct B.C\npublic struct S {}\n"),
                    (path: "src/Other/B.swift", text: "import D"),
                    (path: "Sources/C.swift", text: "import E"),
                    (path: "Tests/T/D.swift", text: "import F"),
                    (path: "", text: "import G"),
                ],
                beside: ["README.md"]
            )
            #expect(upstream.targets == ["Kit", "Other"])
            #expect(upstream.imports == ["Kit": ["A", "B"], "Other": ["D"]])
            #expect(upstream.files == ["Sources/Kit/A.swift", "src/Other/B.swift", "Sources/C.swift", "Tests/T/D.swift", "", "README.md"])
        }

        @Test func `an import passes in the target where the upstream has it`() {
            let upstream = "import UIKit\n"
            for rule in ["foundation import", "platform framework import"] {
                #expect(Self.passes(rule, at: "import UIKit", in: "import A\nimport UIKit\n", from: upstream))
                #expect(!Self.passes(rule, at: "import A", in: "import A\nimport UIKit\n", from: upstream))
                #expect(!Self.passes(rule, at: "let", in: "import UIKit\nlet a = 1\n", from: upstream))
                #expect(!Self.passes(rule, at: "import", in: "import UIKit\n", from: upstream, path: "Sources/Own/A.swift"))
                #expect(!Self.passes(rule, at: "import", in: "import UIKit\n", from: upstream, path: "Package.swift"))
            }
            #expect(!Self.passes("empty target", at: "import", in: "import UIKit\n", from: upstream, path: "Package.swift"))
        }

        @Test(arguments: [(0, 1), (1, 0), (-1, 1), (.max, .max)])
        func `a place outside the file passes nothing`(line: Swift.Int, column: Swift.Int) {
            let text = "public func a(_ i: Int) {}\nextension Data: @retroactive P {}\n"
            let upstream = Fleet.Source.Surface.upstream(of: [(path: "Sources/Kit/Kit.swift", text: text)])
            let page = Fleet.Source.Surface.Page(path: "Sources/Kit/Kit.swift", text: text)
            for rule in [
                "empty target", "nonstandard lock", "legacy lock", "unneeded_override", "AvoidRetroactiveConformances", "architecture foundation type",
                "task sleep", "raw concept", "existential parameter", "foundation import", "int public parameter",
            ] where line < 1 || column < 1 || rule != "empty target" {
                #expect(!page.passes(rule: rule, line: line, column: column, in: upstream), "\(rule)")
            }
            #expect(!page.namesakes(line: line, column: column))
        }

        @Test func `a rule about a declaration passes nothing where no such declaration stands`() {
            let text = "let a = Task.yield()\nfunc b() { Task.yield() }\nfunc yielding() { yield() }\n"
            for word in ["a =", "Task", "yield()\n}"] {
                for rule in ["task sleep", "unneeded_override", "AvoidRetroactiveConformances", "nonstandard lock", "raw concept", "existential parameter"] {
                    #expect(!Self.passes(rule, at: word, in: text, from: ""), "\(rule) at \(word)")
                }
            }
        }

        @Test func `a retroactive conformance to a nested type passes`() {
            let text = "extension A.B: @retroactive C.D {}\nextension [Int]: @retroactive E {}\n"
            #expect(Self.passes("AvoidRetroactiveConformances", at: "C.D", in: text, from: text))
            #expect(!Self.passes("AvoidRetroactiveConformances", at: "C.D", in: text, from: "extension A.B: @retroactive D {}\n"))
            #expect(!Self.passes("AvoidRetroactiveConformances", at: "E", in: text, from: text))
        }

        @Test(arguments: [
            "var a: Int { func own(_ path: String) {}; return 1 }",
            "var a: Int { get { func own(_ path: String) {}; return 1 } }",
            "init() { func own(_ path: String) {} }",
            "subscript(i: Int) -> Int { func own(_ path: String) {}; return 1 }",
            "deinit { func own(_ path: String) {} }",
            "let a = { func own(_ path: String) {} }",
            "func a() { func b() { func own(_ path: String) {} } }",
        ])
        func `a local function passes in the declaration where the upstream has it`(member: Swift.String) {
            let upstream = "extension Kit { final class A { \(member) } }"
            #expect(Self.passes("raw concept", at: "String", in: "final class A { \(member) }", from: "final class A { \(member) }"))
            #expect(Self.passes("raw concept", at: "String", in: upstream, from: upstream))
            #expect(!Self.passes("raw concept", at: "String", in: upstream, from: "extension Kit { final class B { \(member) } }"))
            #expect(!Self.passes("raw concept", at: "String", in: upstream, from: "extension Own { final class A { \(member) } }"))
            #expect(!Self.passes("raw concept", at: "String", in: upstream, from: "extension Kit { final class A { func c() { \(member) } } }"))
        }

        @Test func `a local function of the getter is another than the same one of the setter`() {
            let getter = "struct A { var a: Int { get { func own(_ path: String) {}; return 1 } set {} } }"
            let setter = "struct A { var a: Int { get { 1 } set { func own(_ path: String) {} } } }"
            #expect(!Self.passes("raw concept", at: "String", in: getter, from: setter))
        }

        @Test(arguments: [
            ("struct A { subscript(a: any P, b: any Q) -> Int { 1 } }", "any Q", "struct A { subscript(a: P, b: Q) -> Int { 1 } }", true),
            ("struct A { subscript(a: any P, b: any Q) -> Int { 1 } }", "any Q", "struct A { subscript(a: Q, b: P) -> Int { 1 } }", false),
            ("struct A { init?(a: any P) {} }", "any P", "struct A { init?(a: P) {} }", true),
            ("struct A { init?(a: any P) {} }", "any P", "struct A { init(a: P) {} }", false),
            ("func a(a: any P) {}", "any P", "func a(a: P) {}", true),
            ("func a(a: any P) {}", "any P", "struct A { func a(a: P) {} }", false),
            ("let a = { (a: any P) in 1 }", "any P", "let a = { (a: P) in 1 }", false),
            ("macro a(a: any P) = #b", "any P", "macro a(a: P) = #b", false),
        ])
        func `an existential parameter passes in each kind of declaration`(
            fork: Swift.String,
            word: Swift.String,
            upstream: Swift.String,
            isKept: Swift.Bool
        ) {
            #expect(Self.passes("existential parameter", at: word, in: fork, from: upstream) == isKept)
        }

        @Test func `a witness passes by the protocol it is declared for`() {
            func passes(_ text: Swift.String) -> Swift.Bool {
                Self.passes("existential parameter", at: "any E", in: text, from: "public protocol P { func a(_ e: E) }\n")
            }
            #expect(passes("struct A: Kit.P { func a(_ e: any E) {} }"))
            #expect(passes("struct A {}\nextension A: P { func a(_ e: any E) {} }"))
            #expect(passes("protocol R: P {}\nstruct A: R { func a(_ e: any E) {} }"))
            #expect(!passes("struct A { func a(_ e: any E) {} }"))
            #expect(!passes("struct A: P { func a(_ e: any E) -> Int { 1 } }"))
            #expect(!passes("struct A: P { func a(_ e: E) { let b: any E = e } }"))
            #expect(!passes("func a(_ e: E) { let b: any E = e }"))
        }

        @Test(arguments: [
            ("extension A { public var a: String { \"\" } }", "extension A { public func a() -> String { \"\" } }", true),
            ("extension A { public var a: String { get { \"\" } } }", "extension A { public func a() -> String { \"\" } }", true),
            ("extension A { public var a: String { get throws { \"\" } } }", "extension A { public func a() -> String { \"\" } }", false),
            ("extension A { public var a: String { get { \"\" } set {} } }", "extension A { public func a() -> String { \"\" } }", false),
            ("extension A { public var a: String { \"\" } }", "extension A { public func a() -> Int { 1 } }", false),
            ("extension A { public var a: String { \"\" } }", "extension A { public func b() -> String { \"\" } }", false),
            ("extension A { public static let a: String = \"\" }", "extension A { public func a() -> String { \"\" } }", false),
            ("extension A { var a: String { \"\" } }", "extension A { func a() -> String { \"\" } }", true),
        ])
        func `a property that was a function of the upstream keeps its name`(fork: Swift.String, upstream: Swift.String, isKept: Swift.Bool) {
            #expect(Self.passes("raw concept", at: "a: String", in: fork, from: upstream) == isKept)
        }

        @Test func `the type and the value of a property are not its name`() {
            let text = "extension A { public static let a = \"\" }"
            #expect(!Self.passes("raw concept", at: "a =", in: text, from: text))
            #expect(!Self.passes("raw concept", at: "\"\"", in: "public let a: String = \"\"", from: "public let a: String = \"\""))
        }

        @Test func `an unchanged declaration passes with the head of the type around it`() {
            let mapped = "architecture foundation type"
            #expect(Self.passes(mapped, at: "NSObject", in: "class A: NSObject { var own = 1 }", from: "class A: NSObject { var a = 1 }"))
            #expect(!Self.passes(mapped, at: "NSObject", in: "class A: NSObject { var own = 1 }", from: "class B: NSObject { var own = 1 }"))
            #expect(Self.passes(mapped, at: "Data", in: "extension Data {}", from: "extension Data { var a: Int { 1 } }"))
            #expect(!Self.passes(mapped, at: "Data()", in: "func a() { let d = Data(); own() }", from: "func a() { let d = Data() }"))
            #expect(!Self.passes(mapped, at: "Data()", in: "class A { func a() { let d = Data(); own() } }", from: "class A { func a() { let d = Data() } }"))
            #expect(Self.passes(mapped, at: "Data()", in: "#if X\nlet d = Data()\n#endif", from: "let d = Data()"))
            #expect(Self.passes(mapped, at: "Data()", in: "class A {\n#if X\nlet d = Data()\n#endif\n}", from: "class A { let d = Data() }"))
            #expect(!Self.passes(mapped, at: "Data", in: "import Data", from: "import Data"))
        }

        @Test(arguments: [
            ("final class A { let a = NSRecursiveLock.init() }", "NSRecursiveLock", true),
            ("final class A { let a = Foundation.NSRecursiveLock() }", "Foundation", true),
            ("final class A { let a = Foundation.NSRecursiveLock.init() }", "Foundation", true),
            ("final class A { let a: NSRecursiveLock\ninit() { self.a = NSRecursiveLock() } }", "NSRecursiveLock()", true),
            ("final class A { let a: NSRecursiveLock\ninit() { a = NSRecursiveLock() } }", "NSRecursiveLock()", true),
            ("final class A { let a: NSRecursiveLock\ninit() { b = NSRecursiveLock() } }", "NSRecursiveLock()", false),
            ("final class A { let a: NSRecursiveLock\ninit() { b.a = NSRecursiveLock() } }", "NSRecursiveLock()", false),
            ("final class A { let a: NSRecursiveLock\ninit() { a == NSRecursiveLock() } }", "NSRecursiveLock()", false),
            ("final class A { let a: NSRecursiveLock\ninit() { f() = NSRecursiveLock() } }", "NSRecursiveLock()", false),
            ("final class A { let a: NSRecursiveLock\ninit() { a = b = NSRecursiveLock() } }", "NSRecursiveLock()", false),
            ("final class A { let a: NSRecursiveLock\nfunc f() { g(NSRecursiveLock()) } }", "NSRecursiveLock()", false),
            ("final class A { var a: NSRecursiveLock { NSRecursiveLock() } }", "a:", false),
            ("final class A { var a: NSRecursiveLock { NSRecursiveLock() } }", "NSRecursiveLock()", false),
            ("final class A { let a = NSRecursiveLock.make() }", "NSRecursiveLock", false),
            ("final class A { let a = NSRecursiveLock(), b = 1 }", "let", false),
            ("final class A { let a = NSRecursiveLock(), b = NSRecursiveLock() }", "let", true),
            ("final class A { let (a, b) = NSRecursiveLock() }", "let", true),
            ("let a = NSRecursiveLock()", "let", false),
        ])
        func `a recursive lock passes where a type of the upstream stores one`(fork: Swift.String, word: Swift.String, isKept: Swift.Bool) {
            let upstream = "final class A { private let kept = NSRecursiveLock() }"
            #expect(Self.passes("legacy lock", at: word, in: fork, from: upstream) == isKept)
            #expect(!Self.passes("legacy lock", at: word, in: fork, from: "final class B { private let kept = NSRecursiveLock() }"))
        }

        @Test func `a recursive lock in a signature is found, though the upstream has the signature`() {
            let text = "public func a(_ l: L = NSRecursiveLock(), _ k: K = make()) {}"
            #expect(!Self.passes("legacy lock", at: "NSRecursiveLock()", in: text, from: text))
            #expect(Self.passes("legacy lock", at: "make()", in: text, from: text))
        }

        @Test func `a box passes with the generics of the upstream's class`() {
            let text = "public final class A<T> { let a: Lock<T> }\nfinal class B<T> { let a: Lock<T> }\nfinal class C {}\n"
            #expect(Self.passes("nonstandard lock", at: "A<", in: text, from: text))
            #expect(Self.passes("nonstandard lock", at: "B<", in: text, from: text))
            #expect(!Self.passes("nonstandard lock", at: "C ", in: text, from: text))
            #expect(!Self.passes("nonstandard lock", at: "class A", in: text, from: text))
            #expect(!Self.passes("nonstandard lock", at: "A<", in: text, from: "public final class D<T> { let a: Lock<T> }"))
        }

        @Test func `a stored lock passes at its first word`() {
            let text = "struct A { let a = Mutex(1), b = 2\nvar c: Int { 1 } }"
            #expect(Self.passes("nonstandard lock", at: "let", in: text, from: text))
            #expect(!Self.passes("nonstandard lock", at: "Mutex", in: text, from: text))
            #expect(!Self.passes("nonstandard lock", at: "var", in: text, from: text))
            #expect(!Self.passes("nonstandard lock", at: "let", in: "let a = Mutex(1)", from: "let a = Mutex(1)"))
        }

        @Test func `what a rewrite takes from the upstream's surface is lost`() {
            let upstream = Fleet.Source.Surface.upstream(of: [(path: "Sources/Kit/A.swift", text: "public func a() {}\npublic func b() {}\n")])
            let before = ["public func a() {}", "public func b() {}\npublic func own() {}"]
            #expect(Fleet.Source.Surface.lost(from: before, to: before, in: upstream).isEmpty)
            #expect(Fleet.Source.Surface.lost(from: before, to: ["public func b() {}\npublic func a() {}"], in: upstream).isEmpty)
            #expect(Fleet.Source.Surface.lost(from: before, to: ["public func a() {}"], in: upstream) == ["|func b    "])
            #expect(Fleet.Source.Surface.lost(from: ["public func own() {}"], to: [], in: upstream).isEmpty)
        }

        @Test func `a page is read from its file, and a file that is not there gives none`() throws {
            let root = Fixture.temporaryPath(Fixture.uniqueName())
            try Fixture.createDirectory(root)
            defer { try? Fixture.remove(root) }
            try Fixture.write(bytes: [Byte](utf8: "let a: Kit::Int = 1\n"), to: Fixture.join(root, "A.swift"))
            let page = try #require(Fleet.Source.Surface.Page.read("A.swift", at: "\(root)/"))
            #expect(page.namesakes(line: 1, column: 8))
            #expect(Fleet.Source.Surface.Page.read("B.swift", at: "\(root)/") == nil)
            #expect(Fleet.Source.Surface.Page.read("A.swift", at: "\u{0}") == nil)
        }
    }
#endif
