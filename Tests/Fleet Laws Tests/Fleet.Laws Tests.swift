#if Command
    import Cardinal
    import Tagged
    import Text
    import Test
    import Test_Coverage
    import Git
    import Path
    import Fleet
    import Fleet_Laws
    import Testing

    @Suite
    struct `Fleet.Laws Tests` {
        static func path(_ text: Swift.String) -> Git.Path { Git.Path(rawValue: text)! }

        static let library = """
            public enum Feed {}

            extension Feed {
                public protocol Ledger {
                    var count: Int { get }
                }

                public protocol Sorted: Ledger {}

                @_spi(Internals) public protocol Secret {}

                protocol Inner {}

                public struct Pair<L: Ledger> {
                    public let ledger: L
                }
            }

            public protocol _FeedStore: ~Copyable { func read() }

            public protocol _FeedHidden {}

            extension Feed {
                public typealias Store = _FeedStore
                public typealias Both = Ledger & Sorted
            }
            """

        static func laws(_ functions: Swift.String) -> Fleet.Laws {
            let support = "extension Feed {\n    public enum Laws {}\n}\n\nextension Feed.Laws {\n\(functions)\n}\n"
            return .init(supports: [(Self.path("Tests/Support/Feed.Laws.swift"), support)], libraries: [(Self.path("Sources/Feed/Feed.swift"), library)])
        }

        static func protocols(of function: Swift.String) -> [Swift.String] {
            laws(function).functions.flatMap(\.protocols)
        }

        static let sorted = "    public static func sorted(_ value: some Feed.Sorted) -> Bool { true }"
        static let store = "    public static func store<S: Feed.Store & ~Copyable>(_ value: borrowing S) -> [Violation] { [] }"
        static let count = "    public static func count<L: Feed.Ledger>(_ value: L) -> Bool { true }"

        @Test
        func `the protocols judged are those a type of another package can conform to, under their public names`() {
            let laws = Self.laws("")
            #expect(laws.protocols.map(\.name) == ["Feed.Ledger", "Feed.Sorted", "Feed.Store"])
            #expect(laws.protocols.map(\.line) == [4, 8, 19])
            #expect(laws.protocols.allSatisfy { $0.file.rawValue == "Sources/Feed/Feed.swift" })
        }

        @Test(
            arguments: [
                (count, ["Feed.Ledger"]),
                (store, ["Feed.Store"]),
                (sorted, ["Feed.Sorted"]),
                ("    public static func type<L>(_: L.Type) -> Bool where L: Feed.Ledger { true }", ["Feed.Ledger"]),
                ("    public static func pair<L>(_ pair: Feed.Pair<L>) -> Bool { true }", ["Feed.Ledger"]),
                ("    public static func both(_ value: some Feed.Both) -> Bool { true }", ["Feed.Ledger", "Feed.Sorted"]),
                ("    public static func inside(_ value: some Ledger) -> Bool { true }", ["Feed.Ledger"]),
                ("    public static func other(_ value: some Other.Ledger) -> Bool { true }", []),
                ("    public static func element(_ value: [Feed.Ledger].Element) -> Bool { true }", ["Feed.Ledger"]),
                ("    public static func nested(_ value: Feed.Pair<some Feed.Sorted>.Value) -> Bool { true }", ["Feed.Sorted"]),
            ]
        )
        func `a law belongs to each protocol its signature names, and to no other`(_ function: Swift.String, _ protocols: [Swift.String]) {
            #expect(Self.protocols(of: function) == protocols)
        }

        @Test
        func `a law in a generic type belongs to the protocol that type is bound to`() {
            let support: Fleet.Laws.Source = (
                Self.path("Tests/Support/Feed.Suite.swift"),
                """
                extension Feed {
                    public struct Suite<L: Feed.Ledger> {
                        public let ledger: L
                    }
                }
                """
            )
            let other: Fleet.Laws.Source = (
                Self.path("Tests/Support/Feed.Suite.violations.swift"),
                """
                extension Feed.Suite {
                    public func violations() async -> [Violation] { [] }
                }
                """
            )
            let laws = Fleet.Laws(supports: [support, other], libraries: [(Self.path("Sources/Feed/Feed.swift"), Self.library)])
            #expect(laws.functions.map(\.name) == ["Feed.Suite.violations()"])
            #expect(laws.functions.map(\.protocols) == [["Feed.Ledger"]])
        }

        @Test(
            arguments: [
                ("_ store: Room.Store", ["Room.Store.Interface"]), ("_ make: Make", ["Room.Store.Interface"]), ("_ subject: Subject", ["Room.Store.Interface"]),
                ("_ room: Room", []),
            ]
        )
        func `a law that takes an @Interface type, or a Test Support type that holds one, belongs to its protocol`(_ parameter: Swift.String, _ protocols: [Swift.String]) {
            let library = """
                public struct Room { public let store: Room.Store }

                extension Room {
                    @Interface(.direct)
                    public struct Store: Store.Interface { public protocol Interface { func read() -> Int } }
                }
                """
            let support = """
                extension Room.Laws {
                    public struct Subject { public let store: Room.Store }
                    public typealias Make = () -> Room.Store
                    public static func holds(\(parameter)) -> Bool { let store: Room.Store? = nil; return store == nil }
                }
                """
            let laws = Fleet.Laws(supports: [(Self.path("Room.Laws.swift"), support)], libraries: [(Self.path("Room.swift"), library)])
            #expect(laws.protocols.map(\.name) == ["Room.Store.Interface"])
            #expect(laws.functions.map(\.protocols) == [protocols])
        }

        @Test
        func `a law that takes an @Interface type belongs to the protocols of the @Interface types it requires, and theirs`() {
            let library = """
                public enum Room {}

                extension Room {
                    @Interface(.concrete)
                    public struct Store: Store.Interface { public protocol Interface { var shelf: Shelf { get } } }

                    @Interface(.concrete)
                    public struct Shelf: Shelf.Interface { public protocol Interface { var box: Room.Box { get } } }

                    @Interface(.concrete)
                    public struct Box: Box.Interface { public protocol Interface { func read() -> Int } }

                    @Interface(.concrete)
                    public struct Yard: Yard.Interface { public protocol Interface { func read() -> Int } }
                }
                """
            let support = "extension Room.Laws { public static func reads(_ store: Room.Store) -> Bool { true } }"
            let laws = Fleet.Laws(supports: [(Self.path("Room.Laws.swift"), support)], libraries: [(Self.path("Room.swift"), library)])
            #expect(laws.functions.map(\.protocols) == [["Room.Box.Interface", "Room.Shelf.Interface", "Room.Store.Interface"]])
        }

        @Test
        func `a contract that refines a covered one, or that no covered one requires, stays without a law`() {
            let library = """
                public enum Room {}

                extension Room {
                    @Interface(.concrete)
                    public struct API: API.Interface { public protocol Interface { func read() -> Int } }

                    @Interface(.concrete)
                    public struct Uploads: Uploads.Interface { public protocol Interface { func upload() } }

                    public protocol Refined: Room.API.Interface {}
                }
                """
            let support = "extension Room.Laws { public static func reads(_ api: Room.API) -> Bool { true } }"
            let laws = Fleet.Laws(supports: [(Self.path("Room.Laws.swift"), support)], libraries: [(Self.path("Room.swift"), library)])
            #expect(Fleet.Laws.Verdict(laws) { _ in true }.lawless.map(\.name) == ["Room.Refined", "Room.Uploads.Interface"])
        }

        @Test
        func `a contract that refines two at once is covered by a law for either`() {
            let library = """
                public enum Room {}

                extension Room {
                    public protocol Read {}
                    public protocol Write {}
                    public protocol Both: Room.Read & Room.Write {}
                }
                """
            let support = "extension Room.Laws { public static func both(_ value: some Room.Both) -> Bool { true } }"
            let laws = Fleet.Laws(supports: [(Self.path("Room.Laws.swift"), support)], libraries: [(Self.path("Room.swift"), library)])
            #expect(laws.functions.map(\.protocols) == [["Room.Both"]])
            #expect(Fleet.Laws.Verdict(laws) { _ in true }.lawless.map(\.name) == [])
        }

        @Test
        func `a function is a law where it answers violations, or is static and answers Bool inside Laws`() {
            let support = """
                extension Feed.Laws {
                    public static func swift(_ value: some Feed.Ledger) -> Swift.Bool { true }
                    public func instance(_ value: some Feed.Ledger) -> Bool { true }
                    public static func number(_ value: some Feed.Ledger) -> Int { 0 }
                    public static func silent(_ value: some Feed.Ledger) {}
                    static func hidden(_ value: some Feed.Ledger) -> Bool { true }
                }
                extension Feed { public static func outside(_ value: some Feed.Ledger) -> Bool { true } }
                public func top(_ value: some Feed.Ledger) -> Bool { true }
                public func free(_ value: some Feed.Ledger) -> [Violation] { [] }
                extension [Int] { public func violations() -> [Violation] { [] } }
                public class Suite { public func inClass() -> Violation? { nil } }
                public actor Runner { public func inActor() -> Violation? { nil } }
                """
            let laws = Fleet.Laws(supports: [(Self.path("Laws.swift"), support)], libraries: [(Self.path("Feed.swift"), Self.library)])
            #expect(laws.names == ["Feed.Laws.swift(_:)", "Runner.inActor()", "Suite.inClass()", "[Int].violations()", "free(_:)"])
            #expect(laws.functions.map(\.line) == [2, 13, 12, 11, 10])
        }

        @Test
        func `a law in a class or an actor belongs to the protocol its type is bound to, and to none after that type`() {
            for kind in ["class", "actor"] {
                let support = """
                    public \(kind) Suite<L: Feed.Ledger> { public func inside() -> [Violation] { [] } }
                    public func outside() -> [Violation] { [] }
                    """
                let laws = Fleet.Laws(supports: [(Self.path("Laws.swift"), support)], libraries: [(Self.path("Feed.swift"), Self.library)])
                #expect(laws.functions.map(\.name) == ["Suite.inside()", "outside()"])
                #expect(laws.functions.map(\.protocols) == [["Feed.Ledger"], []])
            }
        }

        @Test
        func `a protocol inside a hidden type, or in no public place, is not judged`() {
            let library = """
                @_spi(Internals) public enum Hidden { public protocol Inside {} }
                public extension Feed { protocol Shown { func read() } }
                extension Feed { protocol Unshown {} }
                """
            let laws = Fleet.Laws(supports: [], libraries: [(Self.path("Feed.swift"), library)])
            #expect(laws.protocols.map(\.name) == ["Feed.Shown"])
        }

        @Test
        func `a protocol with no requirement beyond associated types, its own or inherited, is not judged`() {
            let library = """
                public enum Feed {}

                extension Feed {
                    public protocol Table { associatedtype Owner; associatedtype Rows = Self where Rows == Owner }
                    public protocol Marked: Table, Swift.Sendable, ~Copyable {}
                    public protocol Composed: Feed.Both { typealias Element = Int }
                    public typealias Both = Table & AnyObject
                    public protocol Bound where Self: Feed.Marked {}
                }
                """
            let laws = Fleet.Laws(supports: [], libraries: [(Self.path("Feed.swift"), library)])
            #expect(laws.protocols.isEmpty)
            #expect(laws.unjudged.map(\.name) == ["Feed.Bound", "Feed.Composed", "Feed.Marked", "Feed.Table"])
            #expect(Fleet.Laws.Verdict(laws) { _ in true }.state == .empty)
        }

        @Test(
            arguments: [
                "public protocol Subject { func read() }",
                "public protocol Subject { var count: Int { get } }",
                "public protocol Subject { init() }",
                "public protocol Subject { subscript(_ index: Int) -> Int { get } }",
                "public protocol Subject { #if os(Linux)\n func read()\n #endif\n }",
                "protocol Base { func read() }\npublic protocol Subject: Base {}",
                "protocol Base { var count: Int { get } }\nprotocol Middle: Base {}\npublic protocol Subject where Self: Middle {}",
                "public protocol Subject: Equatable { associatedtype Element }",
            ]
        )
        func `a protocol with a requirement, its own or inherited, needs a law`(_ library: Swift.String) {
            let laws = Fleet.Laws(supports: [], libraries: [(Self.path("Feed.swift"), library)])
            #expect(laws.protocols.map(\.name) == ["Subject"])
            #expect(laws.unjudged.isEmpty)
            #expect(Fleet.Laws.Verdict(laws) { _ in true }.state == .red)
        }

        @Test
        func `a law may name a protocol through an alias of the type that holds it`() {
            let library = "public enum Feed { public enum Room { public protocol Door {} }\npublic typealias Hall = Room }"
            let support = "extension Feed.Laws { public static func opens(_ door: some Feed.Hall.Door) -> Bool { true } }"
            let laws = Fleet.Laws(supports: [(Self.path("Laws.swift"), support)], libraries: [(Self.path("Feed.swift"), library)])
            #expect(laws.functions.map(\.protocols) == [["Feed.Room.Door"]])
        }

        @Test
        func `a law may name a protocol through a public typealias that a dependency declares`() {
            let dependency = "public enum `Tik Tok` {}\npublic typealias TikTok = `Tik Tok`\n"
            let library = """
                extension `Tik Tok` { public enum OAuth {} }

                extension `Tik Tok`.OAuth {
                    @Interface(.concrete)
                    public struct API: API.Interface { public protocol Interface { func read() -> Int } }
                }

                extension TikTok {
                    @Interface(.concrete)
                    public struct Client: Client.Interface { public protocol Interface { var oauth: TikTok.OAuth.API { get } } }
                }
                """
            let support = "extension `Tik Tok`.Laws { public static func reads(_ client: TikTok.Client) -> Bool { true } }"
            func laws(_ dependencies: [Fleet.Laws.Source]) -> Fleet.Laws {
                .init(supports: [(Self.path("Laws.swift"), support)], libraries: [(Self.path("Tik Tok.swift"), library)], dependencies: dependencies)
            }
            let known = laws([(Self.path("TikTok.swift"), dependency)])
            #expect(known.protocols.map(\.name) == ["Tik Tok.Client.Interface", "Tik Tok.OAuth.API.Interface"])
            #expect(known.functions.map(\.protocols) == [["Tik Tok.Client.Interface", "Tik Tok.OAuth.API.Interface"]])
            #expect(laws([]).functions.map(\.protocols) != known.functions.map(\.protocols))
        }

        @Test
        func `an alias of a dependency is not followed where it is private or the package declares the name`() {
            let library = "public enum Room { public protocol Door { func open() } }\npublic enum Hall {}"
            let support = "extension Room.Laws { public static func opens(_ door: some Hall.Door) -> Bool { true } }"
            for dependency in ["public typealias Hall = Room", "typealias Hall = Room"] {
                let laws = Fleet.Laws(
                    supports: [(Self.path("Laws.swift"), support)],
                    libraries: [(Self.path("Room.swift"), library)],
                    dependencies: [(Self.path("Hall.swift"), dependency)]
                )
                #expect(laws.functions.map(\.protocols) == [[]])
            }
        }

        @Test
        func `the laws of a protocol are those that name it`() throws {
            let laws = Self.laws([Self.count, Self.store].joined(separator: "\n"))
            let ledger = try #require(laws.protocols.first)
            #expect(laws.laws(of: ledger).map(\.name) == ["Feed.Laws.count(_:)"])
        }

        @Test
        func `a protocol without a law function is red, by name and file`() {
            let laws = Self.laws([Self.count, Self.store].joined(separator: "\n"))
            let verdict = Fleet.Laws.Verdict(laws) { _ in true }
            #expect(verdict.state == .red)
            #expect(verdict.lawless == [.init(name: "Feed.Sorted", file: Self.path("Sources/Feed/Feed.swift"), line: 8)])
            #expect(verdict.unrun.isEmpty)
        }

        @Test
        func `a law no test runs is red, by name and file, and one absent on this platform is not judged`() {
            let laws = Self.laws([Self.count, Self.store, Self.sorted].joined(separator: "\n"))
            let verdict = Fleet.Laws.Verdict(laws, absent: ["Feed.Laws.store(_:)"]) { $0.name == "Feed.Laws.count(_:)" }
            #expect(verdict.state == .red)
            #expect(verdict.lawless.isEmpty)
            #expect(verdict.unrun.map { "\($0.name) \($0.file.rawValue):\($0.line)" } == ["Feed.Laws.sorted(_:) Tests/Support/Feed.Laws.swift:8"])
            #expect(verdict.absent.map(\.name) == ["Feed.Laws.store(_:)"])
        }

        @Test
        func `a package whose protocols have laws that all ran is green`() {
            let laws = Self.laws([Self.count, Self.store, Self.sorted].joined(separator: "\n"))
            #expect(Fleet.Laws.Verdict(laws) { _ in true }.state == .green)
        }

        @Test
        func `a package without a public protocol does not apply, whatever laws it has`() {
            let laws = Fleet.Laws(supports: [(Self.path("Laws.swift"), "extension Pair.Laws { public static func swap() -> Bool { true } }")])
            #expect(laws.names == ["Pair.Laws.swap()"])
            #expect(Fleet.Laws.Verdict(laws) { _ in false }.state == .empty)
        }

        @Test
        func `a law ran when the coverage record of its own body was counted`() throws {
            let law = try #require(Self.laws(Self.count).functions.first)
            let body = try #require(law.body)
            func record(_ line: Text::Text.Line.Number, _ column: Text::Text.Line.Column, _ count: Cardinal, file: Path::Path = "Tests/Support/Feed.Laws.swift") -> Test::Test.Coverage.Function {
                .init(target: "Tests/Support", mangled: "$s\(line)\(column)\(count)", file: file, line: line, column: column, count: count)
            }
            #expect(law.count(in: [record(body.line, body.column, 0), record(body.line, body.column, 3)]) == 3)
            #expect(law.count(in: [record(body.line, 1, 3), record(body.line, body.column, 3, file: "Other.swift")]) == nil)
        }
    }
#endif
