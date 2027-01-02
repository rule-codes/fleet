#if Command
    import Fleet
    import Git
    import Fleet_Test_Support
    import Testing
    import Version

    @testable import Fleet_Compare

    extension Fleet.Compare {
        @Suite(.instance) struct Test {
            static let source = """
                extension Host.Name {
                    init(lowercasing text: String) {
                        var held = ""
                        for character in text { held.append(character.lowercased()) }
                        self.value = held
                    }

                    var reversedLabels: [String] {
                        let labels = value.split(separator: ".")
                        let reversed = labels.reversed()
                        return reversed.map(String.init)
                    }

                    var short: String {
                        value
                    }

                    func matches(_ other: Host.Name) -> Bool {
                        // a comment is no line of the body
                        value == other.value
                    }
                }
                """

            static func declaration(named name: String) -> Fleet.Compare.Declaration? {
                Fleet.Compare.Source(source).declarations.first { $0.name == name }
            }

            static func candidate(
                _ name: String,
                _ declaration: String,
                in repository: String = "a",
                kind: String = "method",
                depth: Int = 1
            ) -> Fleet.Compare.Candidate {
                .init(repository: .init(owner: "rule-codes", name: repository), module: "A", kind: kind, name: name, declaration: declaration, depth: depth)
            }

            @Test func `functions, initializers and computed properties are read with the length of their bodies`() {
                let read = Fleet.Compare.Source(Self.source).declarations
                #expect(read.map(\.name) == ["init", "reversedLabels", "short", "matches"])
                #expect(read.map(\.length) == [3, 3, 1, 1])
                #expect(read.first?.owner == ["Host", "Name"])
                #expect(read.first?.signature == "init(lowercasing:)")
            }

            @Test func `the words asked for come from the name`() {
                #expect(Self.declaration(named: "reversedLabels")?.words == ["reversed", "labels"])
                #expect(Self.declaration(named: "init")?.words == ["name", "lowercasing"])
                #expect(Fleet.Compare.Declaration.split("base64URLEncoded") == ["base64", "url", "encoded"])
            }

            @Test func `a used package comes first, then the same result, then the lowest package`() throws {
                let declaration = try #require(Self.declaration(named: "reversedLabels"))
                let found = Fleet.Compare.Candidates(
                    declaration: declaration,
                    found: [
                        Self.candidate("B.reversedLabels()", "func reversedLabels() -> Int", in: "low", depth: 1),
                        Self.candidate("C.labelsReversed()", "func labelsReversed() -> [String]", in: "high", depth: 9),
                        Self.candidate("D.reversedLabels()", "func reversedLabels() -> Int", in: "used", depth: 20),
                        Self.candidate("E.reversedLabels()", "func reversedLabels() -> Int", in: "higher", depth: 30),
                        Self.candidate("ReversedLabels", "struct ReversedLabels", in: "used", kind: "struct"),
                    ],
                    using: [.init(owner: "rule-codes", name: "used")]
                )
                #expect(found.ordered.map(\.name) == ["D.reversedLabels()", "C.labelsReversed()", "B.reversedLabels()"])
            }

            @Test func `a part of a word, a test support module and a lone word are no candidate`() throws {
                let declaration = try #require(Self.declaration(named: "matches"))
                let reversed = try #require(Self.declaration(named: "reversedLabels"))
                let support = Fleet.Compare.Candidate(
                    repository: .init(owner: "rule-codes", name: "a"),
                    module: "A_Test_Support",
                    kind: "method",
                    name: "A.reversedLabels()",
                    declaration: "func reversedLabels()"
                )
                #expect(Fleet.Compare.Candidates(declaration: reversed, found: [support]).ordered == [])
                #expect(!Self.candidate("A.unreversedLabels()", "func unreversedLabels()").names(["reversed", "labels"]))
                let lone = Self.candidate("A.matches()", "func matches()")
                #expect(Fleet.Compare.Candidates(declaration: declaration, found: [lone], using: [.init(owner: "rule-codes", name: "a")]).ordered == [])
            }

            @Test func `a candidate the body calls is left out`() throws {
                let declaration = try #require(Self.declaration(named: "reversedLabels"))
                #expect(Self.candidate("Sequence.split(separator:maxSplits:)", "func split()").isCalled(by: declaration))
                #expect(!Self.candidate("A.other(separator:)", "func other()").isCalled(by: declaration))
            }

            @Test func `the packages taken are read from Package resolved`() throws {
                let pins = try Fleet.Compare.Pins(
                    json: """
                        {"pins":[{"identity":"a","location":"https://github.com/rule-codes/A.git","state":{"revision":"a69ba08e8cd276f2b8f7c8f0eb879b8e82dcb2ac"}}]}
                        """
                )
                #expect(pins[.init(owner: "rule-codes", name: "a")]?.checkout == "A")
                #expect(pins[.init(owner: "rule-codes", name: "b")] == nil)
            }

            @Test func `census's answer and interface are read`() throws {
                let answer = try Fleet.Compare.Answer(
                    json: """
                        {"words":["x"],"matches":[{"repository":"rule-codes/a","module":"A","kind":"method","name":"B.x()",\
                        "declaration":"func x()","depth":3,"head":"abc"}],"left":2}
                        """
                )
                #expect(answer.candidates.map(\.depth) == [3])
                #expect(answer.left == 2)
                let types = Fleet.Compare.Answer.types(
                    of: #"{"symbols":[{"kind":"struct","name":"A.B"},{"kind":"method","name":"A.B.c()"}]}"#
                )
                #expect(types == ["A.B"])
            }

            typealias Declaration = Fleet.Compare.Declaration

            @Test func `census is asked for the words of a name, and an answer that is none is refused`() {
                #expect(Fleet.Compare.Answer.location(of: ["a", "b"]) == "https://rule.codes/packages/declarations.json?words=a+b&limit=20000")
                #expect(throws: Fleet.Error.unmeasured("census's answer holds no matches")) { try Fleet.Compare.Answer(json: "{}") }
                #expect(throws: Fleet.Error.self) { try Fleet.Compare.Answer(json: "no json") }
            }

            @Test func `what an answer leaves out is empty, and a match without a repository is none`() throws {
                let answer = try Fleet.Compare.Answer(json: #"{"matches":[{},{"repository":"a"},{"repository":"o/a"}]}"#)
                #expect(
                    answer.candidates == [.init(repository: .init(owner: "o", name: "a"), module: "", kind: "", name: "", declaration: "", depth: .max)]
                )
                #expect(answer.left == 0)
                #expect(Fleet.Compare.Answer.types(of: "no json").isEmpty)
                #expect(Fleet.Compare.Answer.types(of: "{}").isEmpty)
                #expect(Fleet.Compare.Answer.types(of: #"{"symbols":[{"name":"A"},{"kind":"struct"}]}"#).isEmpty)
            }

            @Test func `an initializer is known by its type and labels, and gives its type`() {
                let made = Self.candidate("Host.Name.init(lowercasing:_:)", "init(lowercasing: String)", kind: "init")
                #expect(made.labels == ["lowercasing", "_"])
                #expect(made.names(["name", "lowercasing"]))
                #expect(!made.names(["host"]))
                #expect(made.result == "Host.Name")
                #expect(Self.candidate("A.b", "var b: Int", kind: "property").labels.isEmpty)
            }

            @Test(arguments: [
                ("func f() -> (A) -> B.C", "method", "B.C"), ("func f<T>() -> [T]? where T: A", "method", "[T]"), ("var a: Swift.Int { get }", "property", "Swift.Int"),
                ("static var a: Box<A.B>!", "type.property", "Box"), ("func f()", "method", ""), ("var a", "property", ""),
            ])
            func `the result of a candidate is the type after its last arrow or its colon, bare`(declaration: String, kind: String, result: String) {
                #expect(Self.candidate("A.a", declaration, kind: kind).result == result)
            }

            @Test func `a body calls a type's initializer by its name, a property without brackets, and a call with other labels is another`() throws {
                let declaration = try #require(Fleet.Compare.Source("func f() { _ = Name(lowercasing: a); _ = b.short; Host.other() }").declarations.first)
                #expect(Self.candidate("Host.Name.init(lowercasing:)", "init(lowercasing: String)", kind: "init").isCalled(by: declaration))
                #expect(!Self.candidate("Host.Name.init(raw:)", "init(raw: String)", kind: "init").isCalled(by: declaration))
                #expect(!Self.candidate("A.Name(lowercasing:)", "func f()").names(["host"]))
                #expect(Self.candidate("Host.Name.short", "var short: String", kind: "property").isCalled(by: declaration))
                #expect(!Self.candidate("Host.Name.long", "var long: String", kind: "property").isCalled(by: declaration))
                #expect(!Self.candidate("", "").isCalled(by: declaration))
            }

            @Test func `candidates of one rank and depth stand in the order of repository and name, each once`() throws {
                let declaration = try #require(Self.declaration(named: "reversedLabels"))
                let found = [("B", "b"), ("A", "b"), ("A", "b"), ("C", "a")].map { Self.candidate("\($0).reversedLabels()", "func f()", in: $1) }
                #expect(Fleet.Compare.Candidates(declaration: declaration, found: found).ordered.map(\.name) == ["C.reversedLabels()", "A.reversedLabels()", "B.reversedLabels()"])
                #expect(Fleet.Compare.Candidates.push == 10)
                #expect(Declaration.lines == 3)
            }

            @Test func `a declaration is known by its owner, name, labels and types, and written as it is called`() {
                let function = Declaration(owner: ["A", "B"], name: "f", labels: ["x", "_"], types: ["Int", "C"])
                #expect(function.key == "A.B.f(x:_)Int,C")
                #expect(function.signature == "f(x:_:)")
                #expect(Declaration(owner: [], name: "p", labels: [], kind: .property).signature == "p")
                #expect(Declaration(owner: [], name: "init", labels: ["rawValue"], kind: .initializer).words == ["raw", "value"])
                #expect(Declaration.split("make_URL2 for") == ["make", "url2", "for"])
                #expect(Declaration.split("aURL") == ["a", "url"])
            }

            static let revision = "a69ba08e8cd276f2b8f7c8f0eb879b8e82dcb2ac"

            @Test func `a pin gives its version or its branch, and an entry without an address or a commit is passed over`() throws {
                let pins = try Fleet.Compare.Pins(
                    json: """
                        {"pins":[{"location":"https://github.com/O/A","state":{"revision":"\(Self.revision)","version":"1.2.3"}},
                        {"location":"https://github.com/o/b","state":{"revision":"\(Self.revision)","branch":"main"}},
                        {"location":"https://github.com/o/c","state":{}},{"state":{"revision":"\(Self.revision)"}},{"location":"d","state":{"revision":"\(Self.revision)"}}]}
                        """
                )
                let revision = try #require(Git.Object.ID(rawValue: Self.revision))
                #expect(
                    pins.pins == [
                        .init(owner: "o", name: "a"): .init(checkout: "A", revision: revision, version: Version.Semantic(major: 1, minor: 2, patch: 3)),
                        .init(owner: "o", name: "b"): .init(checkout: "b", revision: revision, isBranch: true),
                    ]
                )
                #expect(throws: Fleet.Error.configuration("Package.resolved holds no pins")) { try Fleet.Compare.Pins(json: "{}") }
                #expect(throws: Fleet.Error.self) { try Fleet.Compare.Pins(json: "no json") }
            }

            @Test func `a body names the types, members and calls it uses`() throws {
                let text = "func f() { let a: Int = b.c; let d: Swift.String = make(x: 1, 2); _ = A.B<C>.D; (e)() }"
                let references = try #require(Fleet.Compare.Source(text).declarations.first).references
                #expect(references.types == ["Int", "Swift.String", "Swift", "C", "A", "B", "D", "A.B", "A.B.D"])
                #expect(references.members == ["c", "B", "D"])
                #expect(references.calls == [.init(name: "make", labels: ["x", "_"])])
            }

            @Test func `a name is read as its parts, without its arguments, blanks and backticks, but with a dot in backticks`() {
                #expect(Fleet.Compare.Source.Visitor.path("A.B<C.D<E>>. `F.g h` ") == ["A", "B", "F.g h"])
                #expect(Fleet.Compare.Source.Visitor.path("A > .B") == ["A", "B"])
                #expect(Fleet.Compare.Source.Visitor.path("").isEmpty)
            }

            @Test func `a declaration stands under the types around it, and one without a body is left out`() {
                let text = """
                    class A { func a() { 1 } }
                    enum B { actor C { func c() { 1 } } ; func b() { 1 } }
                    protocol P { func p() ; init() }
                    extension P.Q { init() { 1 } }
                    struct S {
                        var (x, y) = (1, 2)
                        var stored = 1
                        var untyped = 1 { didSet { } }
                        var both: Int { get { 1 } set { } }
                    }
                    func top() { 1 }
                    """
                let read = Fleet.Compare.Source(text).declarations
                #expect(read.map { ($0.owner + [$0.name]).joined(separator: ".") } == ["A.a", "B.C.c", "B.b", "P.Q.init", "S.both", "top"])
                #expect(read.map(\.result) == ["", "", "", "P.Q", "Int", ""])
                #expect(read.map(\.line) == [1, 2, 2, 4, 9, 11])
            }
        }
    }
#endif
