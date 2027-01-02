import Fleet
import Fleet_Checkout
import Fleet_Test_Support
import Git
import Testing

extension Fleet.Checkout {
    @Suite(.instance) struct Test {
        static let checkout = Fleet.Checkout(
            repository: .init(owner: "rule-codes", name: "rule"),
            dependencies: ["json", "cardinal", "json"],
            targets: ["Fleet Checkout", "Fleet Command"],
            kinds: [.test, .source, .test]
        )

        @Test func `the same facts in another order give the same checkout`() {
            let other = Fleet.Checkout(
                repository: .init(owner: "rule-codes", name: "rule"),
                dependencies: ["cardinal", "json"],
                targets: ["Fleet Command", "Fleet Checkout"],
                kinds: [.source, .test]
            )
            #expect(other == Self.checkout)
            #expect(Self.checkout.dependencies == ["cardinal", "json"])
            #expect(Self.checkout.kinds == [.source, .test])
        }

        @Test func `the query form names each fact once, percent-encoded`() {
            #expect(
                Self.checkout.query
                    == "repository=rule-codes/rule&dependency=cardinal&dependency=json"
                    + "&target=Fleet%20Checkout&target=Fleet%20Command&kind=source&kind=test"
            )
        }

        @Test func `the query form reads back as the same checkout`() throws {
            #expect(try Fleet.Checkout(query: Self.checkout.query) == Self.checkout)
            let odd = Fleet.Checkout(repository: .init(owner: "a", name: "b"), targets: ["x&y=z+ü%"])
            #expect(try Fleet.Checkout(query: odd.query) == odd)
        }

        @Test func `the folder of a nested package is stated, and the package at the top states none`() throws {
            let nested = Fleet.Checkout(repository: .init(owner: "a", name: "b"), folder: "b-app", targets: ["B App"])
            #expect(nested.query == "repository=a/b&folder=b-app&target=B%20App")
            #expect(try Fleet.Checkout(query: nested.query) == nested)
            let top = Fleet.Checkout(repository: .init(owner: "a", name: "b"))
            #expect(top.folder == nil)
            #expect(top.query == "repository=a/b")
            #expect(try Fleet.Checkout(query: "repository=a/b&folder=") == top)
            #expect(try Fleet.Checkout(query: "repository=a/b&folder=.") == top)
        }

        @Test func `a query in another order, with a plus for a space, reads as the same checkout`() throws {
            let read = try Fleet.Checkout(
                query: "kind=test&target=Fleet+Command&kind=source&repository=rule-codes%2Frule"
                    + "&target=Fleet%20Checkout&dependency=json&dependency=cardinal"
            )
            #expect(read == Self.checkout)
        }

        @Test func `what the manifest says of each target is in the query, and the bare checkout leaves it out`() throws {
            let facts = [
                Fleet.Checkout.Target(name: "Shop Tests", tested: "Shop"),
                .init(name: "Shop", own: ["sql", "json", "sql"], reach: ["path"]), .init(name: "Alone"),
            ]
            let checkout = Fleet.Checkout(
                repository: .init(owner: "a", name: "b"),
                targets: ["Shop"],
                leaf: .app,
                inferred: true,
                store: true,
                facts: facts
            )
            #expect(
                checkout.query
                    == "repository=a/b&target=Shop&leaf=app&inferred=true&store=true&read=Alone&read=Shop&own=Shop/json&own=Shop/sql"
                    + "&reach=Shop/path&read=Shop%20Tests&tested=Shop%20Tests/Shop"
            )
            #expect(try Fleet.Checkout(query: checkout.query) == checkout)
            #expect(checkout.bare.query == "repository=a/b&target=Shop")
            #expect(try Fleet.Checkout(query: "repository=a/b&own=Shop/sql").facts == [.init(name: "Shop", own: ["sql"])])
        }

        @Test func `each byte that a query does not keep is a percent sign and two digits`() throws {
            let every = Swift.String(Swift.String.UnicodeScalarView((1..<128).compactMap(Swift.Unicode.Scalar.init(_:))))
            let checkout = Fleet.Checkout(repository: .init(owner: "a", name: "b"), dependencies: ["\n~\u{7F}é", every])
            #expect(checkout.query.hasPrefix("repository=a/b&dependency="))
            #expect(checkout.query.hasSuffix("&dependency=%0A~%7F%C3%A9"))
            #expect(try Fleet.Checkout(query: checkout.query) == checkout)
            #expect(try Fleet.Checkout(query: "repository=a/b&dependency=%c3%A9").dependencies == ["é"])
        }

        @Test(arguments: [
            "leaf=app&leaf=app", "leaf=tree", "inferred=yes", "store=false", "own=Shop", "own=/sql", "reach=Shop/", "repository=a", "target=%ff", "target=%4",
            "target=%:0", "target=%0g", "target=%@1", "=x",
        ])
        func `a fact that is stated twice, badly or by halves is refused`(field: Swift.String) {
            #expect(throws: Fleet.Error.self) { try Fleet.Checkout(query: field.hasPrefix("repository") ? field : "repository=a/b&\(field)") }
        }

        @Test func `a field without a value has an empty one`() throws {
            #expect(try Fleet.Checkout(query: "repository=a/b&dependency").dependencies == [""])
        }

        @Test func `a query with no repository, an unknown field or a wrong kind is refused`() {
            #expect(throws: Fleet.Error.self) { try Fleet.Checkout(query: "target=x") }
            #expect(throws: Fleet.Error.self) { try Fleet.Checkout(query: "repository=a/b&class=product") }
            #expect(throws: Fleet.Error.self) { try Fleet.Checkout(query: "repository=a/b&kind=readme") }
            #expect(throws: Fleet.Error.self) { try Fleet.Checkout(query: "repository=a/b&repository=c/d") }
            #expect(throws: Fleet.Error.self) { try Fleet.Checkout(query: "repository=a/b&target=%G0") }
            #expect(throws: Fleet.Error.self) { try Fleet.Checkout(query: "repository=a/b&folder=c&folder=d") }
            #expect(throws: Fleet.Error.self) { try Fleet.Checkout(query: "repository=a/b&folder=..%2Fc") }
            #expect(throws: Fleet.Error.self) { try Fleet.Checkout(query: "repository=a/b&folder=&folder=d") }
        }
    }
}
