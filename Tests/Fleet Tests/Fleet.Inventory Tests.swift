#if Command
    import Cardinal
    import Git
    import Fleet
    import Fleet_Test_Support
    import Testing

    extension Fleet.Inventory {
        @Suite(.instance) struct Test {
            static let document = """
                {"placement": [
                  {"repository": "rule-codes/byte", "owner": "rule-codes", "visibility": "public", "archived": false,
                   "class": "atom", "vendor": "Stripe", "clash": "Stripe's own iOS SDK", "readme": "E", "platforms": ["apple", "linux"], "embedded-target": "Byte",
                   "ci": "per-issue", "depth": 0,
                   "later": [{"document": "RFC 9846", "follows": false, "reason": "Peers still speak it."}]},
                  {"repository": "rule-forks/swift-case-paths", "owner": "rule-forks", "visibility": "public",
                   "archived": true, "class": "fork", "upstream": "https://github.com/pointfreeco/swift-case-paths",
                   "matches": "1.7.0"},
                  {"repository": "coenttb/notes", "owner": "coenttb", "visibility": "public", "archived": false, "class": null},
                  {"repository": "rule-codes/posix", "owner": "rule-codes", "visibility": "public", "archived": false,
                   "class": "composition", "platform": true}
                ]}
                """

            @Test func `what census_placement answers is read as the inventory is, with what is stated of a repository, or else the class computed`() throws {
                let answer = """
                    [{"repository": "rule-codes/byte", "visibility": "private", "archived": false, "description": "Eight bits.", "computed": "atom", "depth": 0,
                      "statement": {"class": null, "readme": "E", "vendor": "Stripe", "platforms": ["linux"], "embeddedTarget": "Byte"}},
                     {"repository": "rule-codes/iso", "visibility": "private", "statement": {"class": "standard"}, "computed": null}]
                    """
                let inventory = try Fleet.Inventory(Swift.Array(answer.utf8))
                #expect(
                    inventory["rule-codes/byte"]
                        == .init(
                            repository: .init(owner: "rule-codes", name: "byte"),
                            owner: "rule-codes",
                            visibility: "private",
                            kind: "atom",
                            description: "Eight bits.",
                            readme: "E",
                            platforms: ["linux"],
                            embeddedTarget: "Byte",
                            depth: 0,
                            vendor: "Stripe"
                        )
                )
                #expect(inventory["rule-codes/iso"]?.kind == "standard")
                let excluding = #"{"placement":[{"repository":"rule-codes/csv","excludes":[{"what":["section 1"],"reason":"advice","detail":"It asks nothing."}]}]}"#
                #expect(try Fleet.Inventory(Swift.Array(excluding.utf8))["rule-codes/csv"]?.excludes == [.init(what: ["section 1"], reason: "advice", detail: "It asks nothing.")])
                #expect(throws: Fleet.Error.self) { try Fleet.Inventory(Swift.Array(excluding.replacing(#"["section 1"]"#, with: "[]").utf8)) }
            }

            @Test func `a fork's differences are what it leaves out with a kind`() throws {
                let text = #"""
                    {"placement":[{"repository":"rule-forks/a-m","excludes":[
                    {"what":["A.b"],"reason":"on purpose","detail":"gone","kind":"missing"},{"what":["writing"],"reason":"on purpose","detail":"no"},
                    {"what":["A.c()"],"reason":"on purpose","detail":"as RFC 1 says","kind":"test","platform":"macOS"}]}]}
                    """#
                let row = try #require(try Fleet.Inventory(Swift.Array(text.utf8))["rule-forks/a-m"])
                #expect(row.differences == ["missing `A.b`: gone", "test `A.c()` on macOS: as RFC 1 says"])
            }

            @Test func `a row holds every key the document states`() throws {
                let inventory = try Fleet.Inventory(Swift.Array(Self.document.utf8))
                #expect(
                    inventory["rule-codes/byte"]
                        == .init(
                            repository: .init(owner: "rule-codes", name: "byte"),
                            owner: "rule-codes",
                            kind: "atom",
                            readme: "E",
                            platforms: ["apple", "linux"],
                            embeddedTarget: "Byte",
                            ci: "per-issue",
                            depth: 0,
                            vendor: "Stripe",
                            clash: "Stripe's own iOS SDK",
                            later: [.init(document: "RFC 9846", follows: false, reason: "Peers still speak it.")]
                        )
                )
                let fork = try #require(inventory["rule-forks/swift-case-paths"])
                #expect(fork.archived)
                #expect(fork.upstream == "https://github.com/pointfreeco/swift-case-paths")
                #expect(fork.matches == "1.7.0")
                #expect(fork.platforms.isEmpty)
            }

            @Test func `a repository is matched without regard to case`() throws {
                let inventory = try Fleet.Inventory(Swift.Array(Self.document.utf8))
                #expect(inventory["Rule-Codes/Byte"]?.kind == "atom")
            }

            @Test func `a platform package is stated, and absent is not one`() throws {
                let inventory = try Fleet.Inventory(Swift.Array(Self.document.utf8))
                #expect(try #require(inventory["rule-codes/posix"]).platform)
                #expect(try #require(inventory["rule-codes/byte"]).platform == false)
            }

            @Test func `a null class is no class`() throws {
                let inventory = try Fleet.Inventory(Swift.Array(Self.document.utf8))
                #expect(try #require(inventory["coenttb/notes"]).kind == nil)
            }

            @Test func `a repository the document does not hold has no row`() throws {
                #expect(try Fleet.Inventory(Swift.Array(Self.document.utf8))["coenttb/private-product"] == nil)
            }

            @Test func `a document without a placement array is refused`() {
                #expect(throws: Fleet.Error.self) { try Fleet.Inventory(Swift.Array(#"{"rows": []}"#.utf8)) }
                #expect(throws: Fleet.Error.self) { try Fleet.Inventory(Swift.Array("not json".utf8)) }
                #expect(throws: Fleet.Error.self) { try Fleet.Inventory(Swift.Array(#"{"placement": [{"class": "atom"}]}"#.utf8)) }
            }

            @Test func `the forks that are not archived, and the holders of a name, stand in order`() {
                let row = { (owner: Swift.String, name: Swift.String, kind: Swift.String, archived: Swift.Bool) in
                    Fleet.Inventory.Row(repository: .init(owner: owner, name: name), archived: archived, kind: kind)
                }
                let inventory = Fleet.Inventory(rows: [
                    row("rule-forks", "b", "fork", false), row("rule-forks", "a", "fork", false), row("rule-forks", "c", "fork", true),
                    row("rule-codes", "A", "atom", false),
                ])
                #expect(inventory.forks.map(\.repository.description) == ["rule-forks/a", "rule-forks/b"])
                #expect(inventory.holders(of: "a").map(\.description) == ["rule-codes/A", "rule-forks/a"])
                #expect(inventory.neighbours(of: "").isEmpty)
            }

            @Test func `a row's layer is read, and an unknown one is none`() throws {
                let row = { (layer: Swift.String) in Swift.Array(#"{"placement": [{"repository": "a/b", "layer": "\#(layer)"}]}"#.utf8) }
                #expect(try Fleet.Inventory(row("system"))["a/b"]?.layer == .system)
                #expect(try Fleet.Inventory(row("top"))["a/b"]?.layer == nil)
            }

            @Test func `a later document without its reason is refused`() {
                let row = #"{"placement": [{"repository": "rule-codes/byte", "later": [{"document": "RFC 9846", "follows": false}]}]}"#
                #expect(throws: Fleet.Error.self) { try Fleet.Inventory(Swift.Array(row.utf8)) }
            }
        }
    }
#endif
