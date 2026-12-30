#if Command
    import Fleet
    import Testing

    @testable import Fleet_Trap

    @Suite struct `Fleet.Trap.Index Tests` {
        typealias Main = `Fleet.Trap Tests`

        static let source = """
            public protocol Row { func at(_ i: Int) -> Int; var size: Int { get } }
            public struct Box<Value>: Row { public func at(_ i: Int) -> Int { i }; public var size: Int { 1 } }
            public struct Cup: Row { public func at(_ i: Int) -> Int { i }; public var size: Int { 2 } }
            """

        static func index() throws -> Fleet.Trap.Index {
            var index = Fleet.Trap.Index()
            for file in try Main.module(source).files { index.add(file.tree, module: "t", own: true) }
            return index
        }

        @Test func `a member answers for the type it stands in, and an unknown requirement or type has none`() throws {
            let index = try Self.index()
            let size = try #require(index.requirement(named: "size"))
            let at = try #require(index.requirement(named: "at"))
            for usr in [size, at] {
                #expect(index.witnesses(of: usr, on: "$s1t3CupVD").allSatisfy { $0.hasPrefix("s:1t3CupV") })
                #expect(index.witnesses(of: usr, on: "$s1t3CupVD").count == 1)
                #expect(index.witnesses(of: usr, on: "$s1t3BoxVySiGD").count == 1)
                #expect(index.witnesses(of: usr, on: "$sxD").isEmpty)
                #expect(index.witnesses(of: usr, on: "Cup").isEmpty)
                #expect(index.members(witnessing: usr).count == 2)
            }
            #expect(index.witnesses(of: "s:none", on: "$s1t3CupVD").isEmpty)
            #expect(index.members(witnessing: "s:none").isEmpty)
        }

        @Test func `the name of a generic type leaves out what it is made of`() {
            typealias Index = Fleet.Trap.Index
            #expect(Index.nominal("$s1t3BoxVySiGD") == "1t3BoxV")
            #expect(Index.nominal("$s1t3CupVD") == "1t3CupV")
            #expect(Index.nominal("$s1t4KindOySiG") == "1t4KindO")
        }

        @Test func `a type is written without its marks`() {
            #expect(Fleet.Trap.Handed.unmarked("$sSizD") == "Si")
            #expect(Fleet.Trap.Handed.unmarked("SiD") == "Si")
        }

        @Test func `the owner of a member is the innermost type known, and a member of none has no owner`() throws {
            var index = try Self.index()
            index.suppose(try Main.module(Self.source).files.map(\.tree))
            #expect(index.owner(of: "s:1t3CupV2atyS2iF") == "s:1t3CupV")
            #expect(index.owner(of: "s:1t3CupV4LidsV2atyS2iF") == "s:1t3CupV")
            #expect(index.owner(of: "s:1t2atyS2iF") == nil)
            #expect(index.owner(of: "") == nil)
        }

        @Test func `a value a literal starts is known, and one another function gives is not`() throws {
            let places = try Main.split(
                """
                struct S { static let size = 4; let wide = 3; static let bad = -1; func f(_ a: [Int]) { _ = a.prefix(S.size); _ = a.prefix(wide); _ = a.suffix(S.bad) } }
                func make() -> Int { 3 }
                public struct C { private(set) var n: Int = make(); private var m = -1; private var k = 2; let items: [Int]
                    public init(_ a: [Int]) { items = a }
                    public func f() { _ = UInt(n); _ = UInt(m); _ = UInt(k) } }
                """
            )
            #expect(places.findings.isEmpty)
            #expect(places.undecided == ["precondition a.suffix(S.bad)", "conversion UInt(n)", "conversion UInt(m)"])
        }

        @Test func `a step of a collection has callers no one sees, and another internal function has not`() throws {
            let split = try Main.split(
                """
                public struct L { let a: [Int]
                    func index(after i: Int) -> Int { i + 1 }
                    func index(before i: Int) -> Int { i - 1 }
                    func index(_ i: Int, offsetBy n: Int) -> Int { i + n }
                    func index(_ i: Int) -> Int { i + 6 }
                    func jump(_ i: Int) -> Int { i + 7 }
                    public func use() -> Int { index(after: 1) &+ index(before: 1) &+ index(1, offsetBy: 1) &+ jump(1) &+ index(1) }
                }
                """
            )
            #expect(split.findings.isEmpty)
            #expect(split.undecided == ["arithmetic i + 1", "arithmetic i - 1", "arithmetic i + n"])
        }

        @Test func `an empty string a type starts with can be cut by a caller, and one with a letter is undecided`() throws {
            let split = try Main.split(
                "public struct N { private var name = \"\"; private var full = \"a\"; public init() {}; public mutating func cut() { name.removeLast(); full.removeLast() } }"
            )
            #expect(split.findings == ["precondition name.removeLast()"])
            #expect(split.undecided == ["precondition full.removeLast()"])
        }

        @Test func `a counter may start in the initializer`() throws {
            let source = "public struct S { var n: Int; var m: Int; public init(_ k: Int) { n = 0; m = k }; public mutating func f() { n += 1; m += 1 } }"
            #expect(try Main.places(source) == ["arithmetic m += 1"])
        }
    }

    extension Fleet.Trap.Index {
        fileprivate func requirement(named name: Swift.String) -> Swift.String? {
            declarations.first { $0.value.requirement && $0.value.name == name }?.key
        }
    }
#endif
