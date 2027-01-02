#if Command
    import Git
    import ISO_4217
    import Fleet
    import Fleet_Laws
    import Fleet_Readme
    import Fleet_Standard
    import Fleet_Test_Support
    import Testing

    @Suite(.instance)
    struct `Fleet.Readme Tests` {
        static let file = Git.Path(rawValue: "Tests/Support/Laws.swift")!

        static func laws(in text: Swift.String) -> Fleet.Laws { .init(supports: [(file, text)]) }

        static let manifest = """
            // swift-tools-version: 6.2
            import PackageDescription

            let package = Package(
                name: "ietf-rfc-3339",
                platforms: [.macOS(.v26), .iOS("26.0")],
                products: [
                    .library(name: "IETF RFC 3339", targets: ["IETF RFC 3339"]),
                    .executable(name: "rfc3339", targets: ["CLI"]),
                ],
                traits: [.trait(name: "ISO_8601"), "RFC_5322", .default(enabledTraits: [])],
                targets: [
                    .target(name: "IETF RFC 3339"),
                    .target(name: "IETF RFC 3339 Test Support", path: "Tests/Support"),
                    .target(name: "Store Test Support"),
                ]
            )
            """

        static let laws = """
            extension Store {
                public enum Laws {}
            }

            extension Store.Laws {
                public static func violations<Database: ISO.`9075`.Database>(of database: Database) async -> [Violation] {
                    var violations: [Violation] = []
                    expect("a write that throws rolls back", 1, 1)
                    violations.append(Violation(law: "a read sees every write before it", expected: "", actual: ""))
                    return violations
                }

                public static func slug(_ words: String) -> String { words }
            }
            """

        static let interface = """
            {"repository":"rule-codes/ietf-rfc-3339","head":"ad81bb0","platform":"linux","run":"","at":0,"symbols":[
            {"module":"IETF_RFC_3339","kind":"struct","name":"IETF.RFC.3339.DateTime","declaration":"struct DateTime","conformances":[]},
            {"module":"IETF_RFC_3339","kind":"property","name":"IETF.RFC.3339.DateTime.year","declaration":"var year: Int","conformances":[]},
            {"module":"IETF_RFC_3339","kind":"protocol","name":"ISO.`9075`.Database","declaration":"protocol Database","conformances":[]},
            {"module":"IETF_RFC_3339","kind":"protocol","name":"IETF.RFC.3339.Clock","declaration":"protocol Clock","conformances":[]}]}
            """

        static let row = Fleet.Inventory.Row(
            repository: .init(owner: "rule-codes", name: "ietf-rfc-3339"),
            kind: "standard",
            description: "Use this package when you read or write Internet timestamps."
        )

        @Test
        func `the manifest gives its products, traits and platforms`() {
            let manifest = Fleet.Readme.Manifest(Self.manifest)
            #expect(manifest.products == [.init(name: "IETF RFC 3339", kind: "library"), .init(name: "rfc3339", kind: "executable")])
            #expect(manifest.traits == ["ISO_8601", "RFC_5322"])
            #expect(manifest.platforms == ["macOS 26", "iOS 26.0"])
            #expect(manifest.supports == ["Tests/Support", "Sources/Store Test Support"])
            #expect(manifest.sources == ["Sources/IETF RFC 3339", "Tests/Support", "Sources/Store Test Support"])
        }

        @Test
        func `the install line of a library behind a trait names the trait`() {
            let manifest = Fleet.Readme.Manifest(
                """
                let package = Package(
                    name: "product",
                    products: [
                        .library(name: "Product", targets: ["Product"]),
                        .library(name: "Product Macro", targets: ["Product Macro"]),
                        .library(name: "Product Foundation", targets: ["Product Foundation"]),
                    ],
                    traits: [.trait(name: "Macro"), .trait(name: "Foundation"), .default(enabledTraits: ["Foundation"])],
                    targets: []
                )
                """
            )
            let lines = Fleet.Readme.install(repository: .init(owner: "rule-codes", name: "product"), package: "product", manifest: manifest)

            #expect(
                lines == [
                    #"`.package(url: "https://github.com/rule-codes/product", branch: "main")`"#,
                    #"`.product(name: "Product", package: "product")`"#,
                    #"`.product(name: "Product Macro", package: "product")`, which needs `traits: [.defaults, "Macro"]` on the `.package` line"#,
                    #"`.product(name: "Product Foundation", package: "product")`"#,
                ]
            )
        }

        @Test
        func `the trait that names the most words of a library is the one it needs`() {
            let manifest = Fleet.Readme.Manifest(
                """
                let package = Package(
                    name: "product",
                    traits: [.trait(name: "HTTP"), .trait(name: "ClientHTTP"), .trait(name: "ClientProcess"), .trait(name: "RFC_5322")]
                )
                """
            )

            #expect(manifest.trait(of: "Product Server HTTP") == "HTTP")
            #expect(manifest.trait(of: "Product Client HTTP") == "ClientHTTP")
            #expect(manifest.trait(of: "Product Client Process") == "ClientProcess")
            #expect(manifest.trait(of: "Product RFC 5322") == "RFC_5322")
            #expect(manifest.trait(of: "HTTP") == nil)
        }

        @Test
        func `the interface record served by rule.codes groups its symbols by module`() throws {
            let interface = try Fleet.Readme.Interface(
                json: """
                    {"head":"349b749000000000000000000000000000000000","symbols":[{"module":"A","kind":"enum","name":"A"},{"module":"B","kind":"enum","name":"B"},{"module":"A","kind":"struct","name":"A.C"}]}
                    """
            )
            #expect(interface.sha?.rawValue == "349b749000000000000000000000000000000000")
            #expect(interface.modules.map(\.name) == ["A", "B"])
            #expect(interface.modules.first?.symbols.map(\.name) == ["A", "A.C"])
        }

        @Test
        func `the record census interface writes reads as the one rule.codes serves`() throws {
            let record = """
                {"sha":"349b749000000000000000000000000000000000","modules":[
                {"module":"A","symbols":[{"kind":"struct","name":"A"},{"kind":"enum","name":"A.C"}]},
                {"module":"B","symbols":[{"kind":"struct","name":"B"}]}]}
                """
            let served = """
                {"head":"349b749000000000000000000000000000000000","symbols":[{"module":"A","kind":"struct","name":"A"},{"module":"A","kind":"enum","name":"A.C"},
                {"module":"B","kind":"struct","name":"B"}]}
                """
            #expect(try Fleet.Readme.Interface(json: record) == Fleet.Readme.Interface(json: served))
        }

        @Test
        func `a law function is a public function whose result names Violation`() {
            let laws = Self.laws(in: Self.laws)
            #expect(laws.names == ["Store.Laws.violations(of:)"])
        }

        @Test
        func `the README lists what the sources state and nothing else`() throws {
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "ietf-rfc-3339"),
                row: Self.row,
                manifest: .init(Self.manifest),
                interface: try .init(json: Self.interface),
                laws: Self.laws(in: Self.laws)
            )
            #expect(
                readme == """
                    # ietf-rfc-3339

                    An independent implementation of IETF RFC 3339. Not affiliated with, endorsed by or certified by the IETF.

                    Use this package when you read or write Internet timestamps.

                    Class: standard.

                    Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence).

                    Only this package's own tests cover it: no public test program and no public test data does.

                    ## Install

                    - `.package(url: "https://github.com/rule-codes/ietf-rfc-3339", branch: "main")`
                    - `.product(name: "IETF RFC 3339", package: "ietf-rfc-3339")`

                    ## Products

                    - `IETF RFC 3339` (library)
                    - `rfc3339` (executable)

                    ## Traits

                    - `ISO_8601`
                    - `RFC_5322`

                    ## Platforms

                    - macOS 26
                    - iOS 26.0

                    ## Interface

                    ### IETF_RFC_3339

                    - `IETF.RFC.3339.Clock` (protocol)
                    - `IETF.RFC.3339.DateTime` (struct)
                    - ``ISO.`9075`.Database`` (protocol)

                    ## Laws

                    - `Store.Laws.violations(of:)`

                    """
            )
        }

        @Test
        func `a generated module that no library product names is counted, not listed`() throws {
            let manifest = Fleet.Readme.Manifest(
                """
                let package = Package(
                    name: "api",
                    products: [.library(name: "Vendor API", targets: ["Vendor API"])],
                    targets: [.target(name: "Vendor API"), .target(name: "Vendor Types 1"), .target(name: "Vendor Words")]
                )
                """
            )
            func files(_ folder: Swift.String) -> [Swift.String] {
                ["\(folder)/exports.swift", "\(folder)/Generated/A.swift", "\(folder)/Generated/B.swift"]
            }
            #expect(manifest.counted("Sources/Vendor Types 1", files: files("Sources/Vendor Types 1")) == "Vendor_Types_1")
            #expect(manifest.counted("Sources/Vendor API", files: files("Sources/Vendor API")) == nil)
            #expect(manifest.counted("Sources/Vendor Words", files: ["Sources/Vendor Words/A.swift", "Sources/Vendor Words/Generated/B.swift"]) == nil)

            let record = """
                {"head":"ad81bb0","symbols":[
                {"module":"Vendor_API","kind":"struct","name":"Vendor.API"},
                {"module":"Vendor_Types_1","kind":"struct","name":"Vendor.User"},
                {"module":"Vendor_Types_1","kind":"enum","name":"Vendor.Role"}]}
                """
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-interfaces", name: "api"),
                row: nil,
                manifest: manifest,
                interface: try .init(json: record),
                counted: ["Vendor_Types_1"],
                laws: .init()
            )
            #expect(readme.contains("### Vendor_API\n\n- `Vendor.API` (struct)\n"))
            #expect(readme.contains("### Vendor_Types_1\n\n- `2` (generated declarations)\n"))
            #expect(!readme.contains("Vendor.User"))
            let single = Fleet.Readme.render(
                repository: .init(owner: "rule-interfaces", name: "api"),
                row: nil,
                manifest: manifest,
                interface: try .init(json: record),
                counted: ["Vendor_API"],
                laws: .init()
            )
            #expect(single.contains("### Vendor_API\n\n- `1` (generated declaration)\n"))
            #expect(Fleet.Readme.handwritten(in: readme).isEmpty)
        }

        @Test
        func `with no interface record the README has no Interface section`() {
            let laws = Fleet.Laws()
            let readme = Fleet.Readme.render(repository: .init(owner: "rule-codes", name: "buffer"), row: nil, manifest: .init(), interface: nil, laws: laws)
            #expect(readme == "# buffer\n\nLicence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence).\n")
            #expect(Fleet.Readme.findings(existing: readme, generated: readme).isEmpty)
        }

        @Test
        func `the check finds a different README, and names a prose law bullet as a person's text`() {
            let existing = """
                # ietf-rfc-3339

                Prose.

                ## Laws

                - A write that throws rolls back every
                  statement it ran.
                - Parsing accepts `t` and `z` in either case.
                """
            #expect(Fleet.Readme.findings(existing: existing, generated: "# ietf-rfc-3339\n").map(\.code) == ["README-GENERATED", "README-HANDWRITTEN"])
        }

        @Test
        func `the generated Laws section lists the law functions only`() {
            let laws = Self.laws(in: Self.laws)
            let existing = """
                # ietf-rfc-3339

                ## Laws

                - `Store.Laws.violations(of:)`
                - A write that throws rolls back every statement it ran.
                - Parsing accepts `t` and `z` in either
                  case.
                """
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "ietf-rfc-3339"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: laws,
                existing: existing
            )
            #expect(
                readme == """
                    # ietf-rfc-3339

                    Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence).

                    ## Laws

                    - `Store.Laws.violations(of:)`

                    """
            )
            #expect(Fleet.Readme.findings(existing: readme, generated: readme).isEmpty)
            let again = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "ietf-rfc-3339"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: laws,
                existing: readme
            )
            #expect(again == readme)
        }

        static let pair = """
            extension Pair where First: ~Copyable, Second: ~Copyable {
                @frozen
                public enum Laws {}
            }

            extension Pair.Laws where First: Equatable & ~Copyable {
                @inlinable
                public static func equality(_ lhs: borrowing Pair<First, Second>, _ rhs: borrowing Pair<First, Second>) -> Bool {
                    true
                }

                public static func identity(first make: () -> Pair<First, Second>) -> Bool { true }

                static func helper() -> Bool { true }
            }

            extension Carrier.Laws {
                public static func wrap<C: Carrier.`Protocol` & ~Copyable>(_ value: C) -> Bool { true }
            }
            """

        @Test
        func `a static Bool function in a Laws type is a law`() {
            let laws = Self.laws(in: Self.pair)
            #expect(laws.names == ["Carrier.Laws.wrap(_:)", "Pair.Laws.equality(_:_:)", "Pair.Laws.identity(first:)"])
        }

        @Test
        func `overloads of one name are listed once`() {
            let laws = Self.laws(
                in: """
                    extension Initialization.Laws {
                        public static func determinism<T: Initialization.`Protocol`>(_ value: T, observe: (T) -> Int) -> Bool { true }
                        public static func determinism<S: Initialization.Source>(_ value: S, observe: (S) -> Int) -> Bool { true }
                    }
                    """
            )
            #expect(laws.names == ["Initialization.Laws.determinism(_:observe:)"])
        }

        static let shop = """
            extension Shop {
                @Interface(inputConformances: ["Swift.Hashable", "Swift.Sendable"])
                struct Orders: Orders.Interface, Sendable {
                    protocol Interface {
                        func create(_ draft: Shop.Draft, key: Shop.Key?) async throws(Shop.Failure) -> Shop.Order
                        func retrieve(id: Shop.ID, expand: [String]) async throws(Shop.Failure) -> Shop.Order
                        func cancel(id: Shop.ID) async throws(Shop.Failure)
                        func receipt(id: Shop.ID) async throws(Shop.Failure) -> Shop.Receipt
                        func reorder(id: Shop.ID) async throws(Shop.Failure) -> Shop.Order
                    }
                }

                @Interface
                struct Uploads: Uploads.Interface, Sendable {
                    protocol Interface {
                        func put(to address: IETF.RFC.`3986`.URI, _ label: String) async throws(Shop.Failure)
                    }
                }

                @Interface
                struct API: API.Interface, Sendable {
                    protocol Interface {
                        var orders: Shop.Orders { get }
                    }
                }
            }
            """

        static let routes = """
            extension Shop.Orders.Create: HTTP.Operation {
                static var route: HTTP.Route<Input> {
                    .post
                    HTTP.Segment("orders")
                    HTTP.Body.form(Shop.Draft.self)
                    HTTP.Header.Field<Shop.Key>.Optional("Idempotency-Key")
                }
            }

            extension Shop.Orders.Retrieve: HTTP.Operation {
                static var route: HTTP.Route<Input> {
                    .get
                    HTTP.Segment("orders")
                    HTTP.Segment.Value<Shop.ID>()
                    HTTP.Query.Form("expand", Form.Array(String.fields))
                }
            }

            extension Shop {
                extension Orders.Cancel: HTTP.Acknowledged {
                    static var route: HTTP.Route<Input> {
                        get {
                            .delete
                            HTTP.Segment("orders")
                            HTTP.Segment.Value<Shop.ID>()
                        }
                    }
                }
            }

            extension Shop.Orders.Receipt: HTTP.Operation {
                static var route: HTTP.Route<Input> {
                    .get
                    HTTP.Segment("orders")
                    HTTP.Segment.Value<Shop.ID>()
                    HTTP.Segment("receipt")
                }
            }

            extension Shop.Uploads.Put: HTTP.Acknowledged {
                static var route: HTTP.Route<Input> {
                    .put
                    HTTP.Target.Value()
                    HTTP.Content<HTTP.Router.Request, Swift.String.Coder>(Swift.String.Coder())
                }
            }
            """

        @Test
        func `an Interface lists its operations by name, and by method and path where it has a route`() {
            let contracts = Fleet.Readme.contracts(in: [Self.shop, Self.routes])
            #expect(
                contracts == [
                    .init(
                        name: "Shop.Orders",
                        operations: [
                            .init(name: "create(_:key:)", method: "POST", path: "/orders"),
                            .init(name: "retrieve(id:expand:)", method: "GET", path: "/orders/{id}"),
                            .init(name: "cancel(id:)", method: "DELETE", path: "/orders/{id}"),
                            .init(name: "receipt(id:)", method: "GET", path: "/orders/{id}/receipt"),
                            .init(name: "reorder(id:)"),
                        ]
                    ),
                    .init(name: "Shop.Uploads", operations: [.init(name: "put(to:_:)", method: "PUT", path: "{address}")]),
                ]
            )
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "shop"),
                row: nil,
                manifest: .init(),
                interface: nil,
                contracts: contracts,
                laws: .init()
            )
            #expect(
                readme == """
                    # shop

                    Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence).

                    ## Operations

                    ### `Shop.Orders`

                    - `create(_:key:)`: `POST /orders`
                    - `retrieve(id:expand:)`: `GET /orders/{id}`
                    - `cancel(id:)`: `DELETE /orders/{id}`
                    - `receipt(id:)`: `GET /orders/{id}/receipt`
                    - `reorder(id:)`

                    ### `Shop.Uploads`

                    - `put(to:_:)`: `PUT {address}`

                    """
            )
        }

        static let written = """
            extension Shop.Orders.Create: HTTP.Operation {
                static var route: HTTP.Route<Input> {
                    .post
                    "v1/orders"
                    HTTP.Query.Pair("action", "create")
                    HTTP.Query.form(Shop.Orders.Query.self)
                }
            }

            extension Shop.Orders.Retrieve: HTTP.Operation {
                static var route: HTTP.Route<Input> {
                    .get
                    "v1"
                    "orders"
                    \\.id
                    "lines/all"
                }
            }

            extension Shop.Orders.Cancel: HTTP.Acknowledged {
                static var route: HTTP.Route<Input> {
                    HTTP::HTTP.Method.delete
                    HTTP.Target.Prefix("{shop}.example.com")
                    HTTP.Segment("orders")
                    HTTP.Segments.Reserved<Shop.ID>(following: 1, ending: ":cancel")
                    HTTP.Segment("")
                }
            }

            extension Shop.Orders.Receipt: HTTP.Operation {
                static var route: HTTP.Route<Input> {
                    .get
                    Shop.prefix
                    "receipt"
                }
            }

            extension Shop.Orders.Reorder: HTTP.Operation {
                static var route: HTTP.Route<Input> {
                    Shop.routed()
                }
            }

            extension Shop.Uploads.Put: HTTP.Acknowledged {
                static let route: HTTP.Route<Input> = Shop.upload
            }
            """

        @Test
        func `a route is read from key paths, later lines, reserved segments and fixed queries`() {
            let operations = Fleet.Readme.contracts(in: [Self.shop, Self.written])[0].operations
            #expect(
                operations == [
                    .init(name: "create(_:key:)", method: "POST", path: "/v1/orders?action=create"),
                    .init(name: "retrieve(id:expand:)", method: "GET", path: "/v1/orders/{id}/lines/all"),
                    .init(name: "cancel(id:)", method: "DELETE", path: "//{shop}.example.com/orders/{id}:cancel/"),
                    .init(name: "receipt(id:)", method: "GET", isUnread: true),
                    .init(name: "reorder(id:)", isUnread: true),
                ]
            )
        }

        @Test
        func `a QUERY operation is listed with its method`() {
            let search = """
                extension Shop {
                    @Interface
                    struct Search: Search.Interface, Sendable {
                        protocol Interface {
                            func find(_ words: String) async throws(Shop.Failure) -> [Shop.Order]
                        }
                    }
                }

                extension Shop.Search.Find: HTTP.Operation {
                    static var route: HTTP.Route<Input> {
                        .query
                        "v1/search"
                    }
                }
                """
            #expect(
                Fleet.Readme.contracts(in: [search])
                    == [.init(name: "Shop.Search", operations: [.init(name: "find(_:)", method: "QUERY", path: "/v1/search")])]
            )
        }

        @Test
        func `an overload has the route of the type its labels name`() {
            let source = """
                extension Shop {
                    @Interface
                    struct Items {
                        protocol Interface {
                            func get() async throws
                            func get(itemName: String) async throws
                            func callAsFunction(_ query: Shop.Query) async throws
                        }
                    }
                }

                extension Shop.Items.Get: HTTP.Operation {
                    static var route: HTTP.Route<Input> {
                        .get
                        "items"
                    }
                }

                extension Shop.Items.GetItemName: HTTP.Operation {
                    static var route: HTTP.Route<Input> {
                        .get
                        "items"
                        \\.itemName
                    }
                }

                extension Shop.Items.Run: HTTP.Operation {
                    static var route: HTTP.Route<Input> {
                        .post
                        "items/search"
                    }
                }
                """
            #expect(
                Fleet.Readme.contracts(in: [source])[0].operations == [
                    .init(name: "get()", method: "GET", path: "/items"),
                    .init(name: "get(itemName:)", method: "GET", path: "/items/{itemName}"),
                    .init(name: "callAsFunction(_:)", method: "POST", path: "/items/search"),
                ]
            )
        }

        @Test
        func `a route that cannot be read is named as such and never written as the root`() {
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "shop"),
                row: nil,
                manifest: .init(),
                interface: nil,
                contracts: Fleet.Readme.contracts(in: [Self.shop, Self.written]),
                laws: .init()
            )
            #expect(
                readme == """
                    # shop

                    Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence).

                    ## Operations

                    ### `Shop.Orders`

                    - `create(_:key:)`: `POST /v1/orders?action=create`
                    - `retrieve(id:expand:)`: `GET /v1/orders/{id}/lines/all`
                    - `cancel(id:)`: `DELETE //{shop}.example.com/orders/{id}:cancel/`
                    - `receipt(id:)`: `GET`, route not read
                    - `reorder(id:)`: route not read

                    ### `Shop.Uploads`

                    - `put(to:_:)`: route not read

                    """
            )
        }

        @Test
        func `a renamed requirement or a changed route changes the list`() {
            let renamed = Self.shop.replacing("func receipt(id:", with: "func invoice(id:")
            let moved = Self.routes.replacing("HTTP.Segment(\"receipt\")", with: "HTTP.Segment(\"slip\")")
                .replacing(".delete", with: ".post")
            let before = Fleet.Readme.contracts(in: [Self.shop, Self.routes])[0].operations
            let after = Fleet.Readme.contracts(in: [renamed, moved])[0].operations
            #expect(before[3] == .init(name: "receipt(id:)", method: "GET", path: "/orders/{id}/receipt"))
            #expect(after[3] == .init(name: "invoice(id:)"))
            #expect(after[2] == .init(name: "cancel(id:)", method: "POST", path: "/orders/{id}"))
            #expect(Fleet.Readme.contracts(in: [Self.shop, moved])[0].operations[3].path == "/orders/{id}/slip")
        }

        @Test
        func `a name with a raw identifier is written as code that renders whole`() {
            #expect(Fleet.Readme.code("plain(_:)") == "`plain(_:)`")
            #expect(Fleet.Readme.code("ISO.`8824`.Laws.bigEndianBytes(rebuild:)") == "``ISO.`8824`.Laws.bigEndianBytes(rebuild:)``")
            #expect(Fleet.Readme.code("`8824`") == "`` `8824` ``")
            let laws = Fleet.Laws(functions: [.init(name: "ISO.`8824`.Laws.bigEndianBytes(rebuild:)", file: Self.file)])
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "iso-8824"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: laws
            )
            #expect(readme == "# iso-8824\n\nLicence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence).\n\n## Laws\n\n- ``ISO.`8824`.Laws.bigEndianBytes(rebuild:)``\n")
            let again = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "iso-8824"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: laws,
                existing: readme
            )
            #expect(again == readme)
        }

        @Test
        func `a private repository gets its description and class from its row, and its protocols from its checkout`() {
            let manifest = Fleet.Readme.Manifest(Self.manifest)
            let row = Fleet.Inventory.Row(
                repository: .init(owner: "private-owner", name: "ledger"),
                visibility: "private",
                kind: "standard",
                description: "Use this package when you read or write Internet timestamps."
            )
            let interface = Fleet.Readme.Interface(
                sha: nil,
                modules: [
                    .init(
                        name: "IETF_RFC_3339",
                        symbols: [
                            .init(kind: "struct", name: "IETF.RFC.3339.DateTime"),
                            .init(kind: "protocol", name: "IETF.RFC.3339.Clock"),
                        ]
                    )
                ]
            )
            let laws = Fleet.Laws()
            let readme = Fleet.Readme.render(repository: row.repository, row: row, manifest: manifest, interface: interface, laws: laws)
            #expect(readme.contains("\nUse this package when you read or write Internet timestamps.\n"))
            #expect(readme.contains("\nClass: standard.\n"))
            #expect(readme.contains("- `IETF.RFC.3339.Clock` (protocol)"))
            #expect(Fleet.Readme.findings(existing: readme, generated: readme).isEmpty)
        }

        static let offer = """
            {"dated":"2026-12-01","currency":"EUR","selling":false,"tiers":[
            {"size":"micro","staffBelow":10,"yearly":1000,"buyout":5000},
            {"size":"small","staffBelow":50,"yearly":5000,"buyout":25000},
            {"size":"large","staffBelow":null,"yearly":null,"buyout":null}],"freeBelow":100000}
            """

        @Test
        func `the licence line names the lowest yearly price of the published offer`() throws {
            let offer = try Fleet.Readme.Offer(json: Self.offer)
            #expect(offer.least == 1000)
            #expect(offer.price == "€1,000")
            #expect(
                Fleet.Readme.licence(offer)
                    == "Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year."
            )
            #expect(try Fleet.Readme.Offer(currency: .init("USD"), yearly: [1_250_000, 900]).price == "USD 900")
            #expect(try Fleet.Readme.Offer(currency: .init("EUR"), yearly: []).price == nil)
            #expect(throws: Fleet.Error.self) { try Fleet.Readme.Offer(json: #"{"tiers": []}"#) }
            #expect(throws: Fleet.Error.self) { try Fleet.Readme.Offer(json: "not json") }
            #expect(throws: Fleet.Error.self) { try Fleet.Readme.Offer(json: #"{"currency": "euro", "tiers": []}"#) }
        }

        @Test
        func `a vendor interface starts as unofficial, and the licence stands above the install lines`() throws {
            let manifest = Fleet.Readme.Manifest(
                """
                let package = Package(
                    name: "stripe",
                    products: [
                        .library(name: "Stripe", targets: ["Stripe"]),
                        .library(name: "Stripe HTTP Client", targets: ["Stripe HTTP Client"]),
                    ],
                    targets: [.target(name: "Stripe")]
                )
                """
            )
            #expect(manifest.module == "Stripe")
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "stripe"),
                row: .init(
                    repository: .init(owner: "rule-codes", name: "stripe"),
                    description: "Use this package when a program takes payments through Stripe.",
                    vendor: "Stripe"
                ),
                manifest: manifest,
                interface: nil,
                offer: try .init(json: Self.offer),
                laws: .init()
            )
            #expect(
                readme == """
                    # stripe

                    An unofficial interface for the Stripe API. Not affiliated with or endorsed by Stripe.

                    Use this package when a program takes payments through Stripe.

                    Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

                    ## Install

                    - `.package(url: "https://github.com/rule-codes/stripe", branch: "main")`
                    - `.product(name: "Stripe", package: "stripe")`
                    - `.product(name: "Stripe HTTP Client", package: "stripe")`

                    ## Products

                    - `Stripe` (library)
                    - `Stripe HTTP Client` (library)

                    """
            )
        }

        @Test
        func `the later documents a statement answers have one line each, above what is left out`() {
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "ietf-rfc-3339"),
                row: .init(
                    repository: .init(owner: "rule-codes", name: "ietf-rfc-3339"),
                    later: [
                        .init(document: "RFC 9557", follows: true, reason: "The offset suffix is read."),
                        .init(document: "RFC 9999", follows: false, reason: "No peer writes it."),
                    ]
                ),
                manifest: .init(),
                interface: nil,
                laws: .init(),
                existing: "# old\n\n## Later documents\n\n- Follows RFC 1: by hand.\n\n## Left out\n\n- A part.\n"
            )
            #expect(
                readme == """
                    # ietf-rfc-3339

                    Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence).

                    ## Later documents

                    - Follows RFC 9557: The offset suffix is read.
                    - Does not follow RFC 9999: No peer writes it.

                    ## Left out

                    - A part.

                    """
            )
        }

        @Test
        func `a private repository's README states no licence, and its vendor and clash come from its row`() {
            let row = Fleet.Inventory.Row(
                repository: .init(owner: "private-owner", name: "ledger"),
                visibility: "private",
                vendor: "Stripe",
                clash: "stripe/stripe-ios Stripe -"
            )
            let readme = Fleet.Readme.render(repository: .init(owner: "private-owner", name: "ledger"), row: row, manifest: .init(), interface: nil, laws: .init())
            #expect(readme == "# ledger\n\nAn unofficial interface for the Stripe API. Not affiliated with or endorsed by Stripe.\n")
        }

        private static func readme(
            of repository: Fleet.Repository.Slug,
            clashes: Swift.String? = nil,
            carried: [Fleet.Readme.Clash] = []
        ) throws -> Swift.String {
            let product = repository.name
            return Fleet.Readme.render(
                repository: repository,
                row: nil,
                manifest: .init(#"let package = Package(name: "p", products: [.library(name: "\#(product)", targets: [])])"#),
                interface: nil,
                laws: .init(),
                clashes: try Fleet.Readme.Clash.stated(clashes, of: repository),
                carried: carried
            )
        }

        @Test
        func `a clash that an alias solves gives the line of their product`() throws {
            let readme = try Self.readme(of: .init(owner: "rule-codes", name: "tagged"), clashes: "pointfreeco/swift-tagged Tagged PointFreeTagged")
            #expect(readme.contains("Module `Tagged` here has the same name as the one of pointfreeco/swift-tagged; to use both, write:\n\n"))
            #expect(readme.contains(#"`.product(name: "Tagged", package: "swift-tagged", moduleAliases: ["Tagged": "PointFreeTagged"])`"#))
        }

        @Test
        func `the line names their product where it is not named as the module`() throws {
            let readme = try Self.readme(of: .init(owner: "rule-codes", name: "lazy"), clashes: "guillermomuntaner/Burritos Lazy BurritosLazy Burritos")
            #expect(readme.contains(#"`.product(name: "Burritos", package: "Burritos", moduleAliases: ["Lazy": "BurritosLazy"])`"#))
        }

        @Test
        func `an alias on ours names this package's product`() throws {
            let readme = try Self.readme(of: .init(owner: "rule-codes", name: "shared"), clashes: "peripheryapp/periphery Shared ours:RuleShared")
            #expect(readme.contains(#"`.product(name: "shared", package: "shared", moduleAliases: ["Shared": "RuleShared"])`"#))
        }

        @Test
        func `a clash that no alias is known to solve says so, without a line`() throws {
            let readme = try Self.readme(of: .init(owner: "rule-codes", name: "command"), clashes: "mxcl/swift-sh Command -")
            #expect(readme.contains("Module `Command` here has the same name as the one of mxcl/swift-sh, and no alias is known to build both into one app."))
            #expect(!readme.contains("moduleAliases"))
        }

        @Test
        func `a package carries the module clash of one beneath it, and not its package name clash`() throws {
            let takes = ["rule-codes/a": ["rule-codes/b"], "rule-codes/b": ["rule-codes/tagged", "rule-codes/time"]]
            let stated = [
                "rule-codes/tagged": "pointfreeco/swift-tagged Tagged PointFreeTagged",
                "rule-codes/time": "davedelong/time Time DaveTime",
            ]
            let carried = try Fleet.Readme.Clash.carried(by: .init(owner: "rule-codes", name: "a"), takes: takes) { stated[$0] }
            #expect(carried == [.init(other: .init(owner: "pointfreeco", name: "swift-tagged"), module: "Tagged", alias: .theirs("PointFreeTagged"))])
            #expect(try Self.readme(of: .init(owner: "rule-codes", name: "a"), carried: carried).contains(#"package: "swift-tagged""#))
        }

        @Test
        func `a package without a clash says nothing of one`() throws {
            #expect(try Fleet.Readme.Clash.carried(by: .init(owner: "rule-codes", name: "a"), takes: ["rule-codes/a": ["rule-codes/b"]]) { _ in nil }.isEmpty)
            #expect(try !Self.readme(of: .init(owner: "rule-codes", name: "a")).contains("same name"))
        }

        @Test
        func `two other packages of the same package name have one sentence each`() throws {
            let readme = try Self.readme(of: .init(owner: "rule-codes", name: "time"), clashes: "davedelong/time Time x;dreymonde/Time Time x")
            #expect(readme.contains("also wants davedelong/time must take davedelong/time as a copy or fork under another name and give its `Time` module an alias with `moduleAliases`."))
            #expect(readme.contains("also wants dreymonde/Time must take dreymonde/Time as a copy or fork"))
        }

        @Test
        func `a package of the same name whose module differs names no alias`() throws {
            let readme = try Self.readme(of: .init(owner: "rule-codes", name: "skip"), clashes: "skiptools/skip - -")
            #expect(readme.contains("must take skiptools/skip as a copy or fork under another name.\n"))
        }

        @Test
        func `a clash statement that is no entry is refused`() {
            #expect(throws: Fleet.Error.self) { try Fleet.Readme.Clash.stated("Stripe's own iOS SDK", of: .init(owner: "rule-codes", name: "stripe")) }
        }

        static let notice = """
            ## Notice

            Parts of `Clock` are adapted from swift-clocks, MIT licence:

                Copyright (c) 2022 Point-Free, Inc.
            Permission is hereby granted, free of charge, …

            ### Apache 2.0

            - Keep this notice.
            """

        @Test
        func `rendering over a README with a Notice section keeps that section word for word`() {
            let laws = Self.laws(in: Self.laws)
            let existing = "# clock\n\nOld prose.\n\n" + Self.notice + "\n\n## Laws\n\n- `Store.Laws.violations(of:)`\n"
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: laws,
                existing: existing
            )
            #expect(Fleet.Readme.Kept.notice.section(in: readme) == Self.notice)
            #expect(readme.hasSuffix("\n" + Self.notice + "\n"))
            let again = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: laws,
                existing: readme
            )
            #expect(again == readme)
            #expect(Fleet.Readme.findings(existing: readme, generated: again).isEmpty)
        }

        @Test
        func `the check reports a README that lost the Notice section an earlier version held`() {
            let laws = Fleet.Laws()
            let earlier = "# clock\n\n" + Self.notice + "\n"
            let present = Fleet.Readme.render(repository: .init(owner: "rule-codes", name: "clock"), row: nil, manifest: .init(), interface: nil, laws: laws)
            #expect(Fleet.Readme.Kept.notice.section(in: present) == nil)
            let findings = Fleet.Readme.findings(existing: present, generated: present, earlier: earlier)
            #expect(findings == [.lost(.notice)])
            #expect(findings.map(\.code) == ["README-NOTICE"])
            let restored = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: laws,
                existing: present,
                earlier: earlier
            )
            #expect(Fleet.Readme.Kept.notice.section(in: restored) == Self.notice)
        }

        static let leftOut = """
            ## Left out

            - Section 9: no sender writes it.

            ```text
            ## no heading
            ```
            """

        @Test
        func `rendering keeps a Left out section word for word before the notice`() {
            let existing = "# clock\n\n" + Self.notice + "\n\n## Stale\n\nOld prose.\n\n" + Self.leftOut + "\n"
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: .init(),
                existing: existing
            )
            #expect(readme.hasSuffix("\n\n" + Self.leftOut + "\n\n" + Self.notice + "\n"))
            #expect(!readme.contains("Stale"))
            let again = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: .init(),
                existing: readme
            )
            #expect(again == readme)
            #expect(Fleet.Readme.findings(existing: readme, generated: again).isEmpty)
        }

        @Test
        func `a Left out section a README lost comes back and is reported`() {
            let laws = Fleet.Laws()
            let present = Fleet.Readme.render(repository: .init(owner: "rule-codes", name: "clock"), row: nil, manifest: .init(), interface: nil, laws: laws)
            let earlier = "# clock\n\n" + Self.leftOut + "\n"
            let findings = Fleet.Readme.findings(existing: present, generated: present, earlier: earlier)
            #expect(findings == [.lost(.leftOut)])
            #expect(findings.map(\.code) == ["README-LEFT-OUT"])
            let restored = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: laws,
                existing: present,
                earlier: earlier
            )
            #expect(Fleet.Readme.Kept.leftOut.section(in: restored) == Self.leftOut)
        }

        static let start = """
            ## Start

            Put this in `Lint.swift`:

            ```swift
            // swift-linter-tools-version: 0.1
            ## no heading
            ```
            """

        static func started(existing: Swift.String?, earlier: Swift.String? = nil) -> Swift.String {
            let manifest = Fleet.Readme.Manifest(
                "let package = Package(name: \"clock\", platforms: [.macOS(.v27)], products: [.library(name: \"Clock\", targets: [\"Clock\"])])"
            )
            return Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: manifest,
                interface: nil,
                laws: .init(),
                existing: existing,
                earlier: earlier
            )
        }

        @Test
        func `rendering keeps a Start section word for word under the install lines`() {
            let readme = Self.started(existing: "# clock\n\n" + Self.notice + "\n\n" + Self.start + "\n")
            #expect(readme.contains("`\n\n" + Self.start + "\n\n## Products\n"))
            #expect(readme.hasSuffix("\n\n" + Self.notice + "\n"))
            #expect(Self.started(existing: readme) == readme)
            #expect(Fleet.Readme.handwritten(in: readme).isEmpty)
        }

        @Test
        func `a Start section a README lost comes back and is reported`() {
            let present = Self.started(existing: nil)
            let earlier = "# clock\n\n" + Self.start + "\n"
            let findings = Fleet.Readme.findings(existing: present, generated: present, earlier: earlier)
            #expect(findings == [.lost(.start)])
            #expect(findings.map(\.code) == ["README-START"])
            #expect(findings.first?.message.contains("held one; how a newcomer starts stays stated. ") == true)
            #expect(Fleet.Readme.Kept.start.section(in: Self.started(existing: present, earlier: earlier)) == Self.start)
        }

        static func render(_ standard: Fleet.Standard?, existing: Swift.String) -> Swift.String {
            Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: .init(),
                standard: standard,
                existing: existing
            )
        }

        @Test
        func `a package that states what it leaves out of its document has the section written from that`() {
            let standard = Fleet.Standard(
                document: .rfc("1"),
                omissions: [
                    .init(clauses: [.section("1"), .section("1.2"), .section("A"), .rule("row")], reason: "advice", detail: "It asks nothing."),
                    .init(clauses: [.section("3")], reason: "another package", detail: "owner/media"),
                    .init(clauses: [.rule("ALPHA"), .rule("DIGIT")], reason: "obsolete", detail: "Nobody writes them."),
                    .init(clauses: [.section("4")], reason: "not done yet", detail: "owner/Issues#7"),
                    .init(clauses: [.section("5")], reason: "not done yet", detail: "one day"),
                    .init(clauses: [.section("6")], reason: "too hard"),
                    .init(clauses: [.section("7")], reason: "advice", detail: "It asks nothing.", words: ["reading backwards"]),
                    .init(clauses: [], reason: "obsolete", detail: "Nobody asks.", words: ["the old form"]),
                    .init(clauses: [.sentence("1-a"), .sentence("2-b")], reason: "too hard"),
                ]
            )
            let written = """
                ## Left out

                - Sections 1 and 1.2, appendix A and the rule `row`: advice that code cannot carry out. It asks nothing.
                - Section 3: in another package: owner/media
                - The rules `ALPHA` and `DIGIT`: obsolete. Nobody writes them.
                - Section 4: not done yet, [owner/Issues#7](https://github.com/owner/Issues/issues/7)
                - Section 5: not done yet, one day
                - Section 6: too hard
                - Section 7 and reading backwards: advice that code cannot carry out. It asks nothing.
                - The old form: obsolete. Nobody asks.
                - The sentences `1-a` and `2-b`: too hard
                """
            let readme = Self.render(standard, existing: "# clock\n\n" + Self.leftOut + "\n\n" + Self.notice + "\n")
            #expect(readme.hasSuffix("\n\n" + written + "\n\n" + Self.notice + "\n"))
            #expect(Self.render(standard, existing: readme) == readme)
            #expect(Fleet.Readme.handwritten(in: readme).isEmpty)
            #expect(!Self.render(.init(document: .rfc("1")), existing: readme).contains("Left out"))
            #expect(Self.render(nil, existing: readme) == readme)
        }

        @Test
        func `a package without a Left out section gets none`() {
            let readme = Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: .init(),
                existing: "# clock\n"
            )
            #expect(readme == "# clock\n\n" + Fleet.Readme.licence(nil) + "\n")
        }

        static let fenced = """
            ## Notice

            ```text
            ## COPYRIGHT HOLDERS
            Copyright (c) 1998
            ```

            ~~~~
            ```
            ## Laws
            ~~~
            ~~~~

            The end.
            """

        @Test
        func `a line inside a fenced block is no heading`() {
            let text = "# iso-8824\n\n" + Self.fenced + "\n\n## Laws\n\n```\n- no law\n## Notice\n```\n\n- `a law`\n"
            #expect(Fleet.Readme.Kept.notice.section(in: text) == Self.fenced)
            #expect(Fleet.Readme.bullets(in: text) == ["`a law`"])
        }

        @Test
        func `nothing the generator writes, and nothing it keeps, is a person's text`() throws {
            let clashes = ["apple/swift-log Log Logs", "apple/ietf-rfc-3339 Log -", "apple/swift-log Log ours:Logs", "apple/swift-log Log -"]
            for clash in clashes {
                let readme = Fleet.Readme.render(
                    repository: .init(owner: "rule-codes", name: "ietf-rfc-3339"),
                    row: .init(
                        repository: .init(owner: "rule-codes", name: "ietf-rfc-3339"),
                        kind: "standard",
                        description: "Use this package when you read timestamps.",
                        vendor: "Stripe",
                        later: [.init(document: "RFC 9557", follows: true, reason: "it reads them")]
                    ),
                    manifest: .init(Self.manifest),
                    interface: try .init(json: Self.interface),
                    contracts: Fleet.Readme.contracts(in: [Self.shop, Self.routes]),
                    laws: Self.laws(in: Self.laws),
                    clashes: try Fleet.Readme.Clash.stated(clash, of: .init(owner: "rule-codes", name: "ietf-rfc-3339")),
                    existing: "# x\n\n" + Self.leftOut + "\n\n" + Self.fenced + "\n"
                )
                #expect(Fleet.Readme.Section.allCases.allSatisfy { readme.contains("\n\($0.rawValue)\n") }, "\(readme)")
                #expect(Fleet.Readme.handwritten(in: readme).isEmpty, "\(Fleet.Readme.handwritten(in: readme))")
            }
            #expect(Fleet.Readme.handwritten(in: nil).isEmpty)
        }

        @Test
        func `only a licence line the generator wrote is renewed, whatever its price, and every other byte stays`() throws {
            let offer = try Fleet.Readme.Offer(json: #"{"currency": "EUR", "tiers": [{"yearly": 2000}]}"#)
            let line = Fleet.Readme.licence(offer)
            func readme(_ line: Swift.String) -> Swift.String {
                "# clock\n\nIt ticks.  \n\n\(line)\n\n## Products\n\n- `Clock` (library), which shows it\n\n\n\(line)\n\n~~~\n\(line)\n~~~"
            }
            func opening(_ line: Swift.String) -> Swift.String {
                readme(line).replacing("It ticks.  \n\n\(line)\n", with: "It ticks.  \n\n\(Fleet.Readme.licence(offer))\n", maxReplacements: 1)
            }
            for price in [", from €1,000 a year", ", from €950 a year", ", from USD 1,250,000 a year", ""] {
                let old = line.replacing(", from €2,000 a year", with: price)
                #expect(Fleet.Readme.renewed(readme(old), offer: offer) == opening(old), "\(price)")
            }
            let own = [
                line.replacing("€2,000", with: "€1000"),
                line.replacing("€2,000", with: "about €1,000"),
                line.replacing("€2,000", with: "€1,000").replacing(" a year.", with: " a year. Ask us."),
                line.replacing("AGPL 3.0 only", with: "MIT").replacing("€2,000", with: "€1,000"),
                line.replacing("€2,000", with: "€1,000") + " ",
                line.replacing("€2,000", with: "€"),
                line.replacing("€2,000", with: "€no"),
                line.replacing("€2,000", with: "x-y 1,000"),
                line.replacing(" a year.", with: " each year."),
                line,
            ]
            for line in own { #expect(Fleet.Readme.renewed(readme(line), offer: offer) == readme(line), "\(line)") }
            let fenced = "# clock\n\n```\n\(line.replacing("€2,000", with: "€1,000"))\n```\n"
            #expect(Fleet.Readme.renewed(fenced, offer: offer) == fenced)
            let old = readme(line.replacing("€2,000", with: "€1,000"))
            #expect(Fleet.Readme.renewed(old, from: "# other\n\n\(line)\n") == Fleet.Readme.renewed(old, offer: offer))
            #expect(Fleet.Readme.renewed(old, from: "# other\n") == nil)
            #expect(Fleet.Readme.renewed(fenced, from: old) == nil)
        }

        @Test
        func `the affiliation line goes below the title of a person's README, which keeps its text`() throws {
            let line = "Not affiliated with or endorsed by Google."
            let person = "# google-protocol-buffers\n\nOwn words.  \n\n## Notes\n\n- one\n"
            let placed = Fleet.Readme.placed(independence: line, in: person)
            #expect(placed == "# google-protocol-buffers\n\n\(line)\n\nOwn words.  \n\n## Notes\n\n- one\n")
            #expect(Fleet.Readme.placed(independence: line, in: placed) == placed)
            #expect(Fleet.Readme.placed(independence: line, in: "Own words.\n") == "\(line)\n\nOwn words.\n")
            let own = "# google-x\n\nThis is not affiliated with Google.\n"
            #expect(Fleet.Readme.placed(independence: line, in: own) == own)
            #expect(Fleet.Readme.renewed(person, from: placed) == placed)
            #expect(Fleet.Readme.renewed(placed, from: placed) == nil)
        }

        @Test
        func `the check asks a README for the affiliation line that the generator writes`() {
            let generated = "# google-x\n\nNot affiliated with or endorsed by Google.\n"
            let findings = Fleet.Readme.findings(existing: "# google-x\n\nOwn words.\n", generated: generated)
            #expect(findings.map(\.code) == ["README-GENERATED", "README-HANDWRITTEN", "README-INDEPENDENCE"])
            #expect(!Fleet.Readme.findings(existing: generated, generated: generated).map(\.code).contains("README-INDEPENDENCE"))
        }

        @Test
        func `a section, a paragraph, a code block and a remark on an item are a person's text`() {
            let generated = "# clock\n\nA clock.\n\nLicence: AGPL 3.0 only.\n\n## Products\n\n- `Clock` (library)\n"
            #expect(Fleet.Readme.handwritten(in: generated).isEmpty)
            #expect(Fleet.Readme.handwritten(in: generated + "- `Clock.now()` (static method)\n").isEmpty)
            #expect(Fleet.Readme.handwritten(in: generated + "\n## Limits\n\n- None.\n") == ["## Limits"])
            #expect(Fleet.Readme.handwritten(in: generated.replacing("A clock.", with: "A clock.\n\nIt ticks.")) == ["It ticks."])
            #expect(Fleet.Readme.handwritten(in: generated + "- `Clock Face` (library), which shows it\n") == ["- `Clock Face` (library), which shows it"])
            #expect(Fleet.Readme.handwritten(in: generated + "\n```swift\n- `a`\n```\n") == ["```swift", "- `a`", "```"])
            #expect(Fleet.Readme.handwritten(in: "# clock\n\nA clock.\n") == ["A clock."])
            let findings = Fleet.Readme.findings(existing: generated + "\n## Limits\n", generated: generated)
            #expect(findings.map(\.code) == ["README-GENERATED", "README-HANDWRITTEN"])
            #expect(findings.last?.message.contains("`## Limits`") == true)
        }

        @Test
        func `a stale interface record is reported in place of a difference`() {
            let findings = Fleet.Readme.findings(existing: "a", generated: "b", stale: true)
            #expect(findings.map(\.code) == ["README-INTERFACE-STALE"])
            #expect(Fleet.Readme.findings(existing: "a", generated: "a", stale: true) == [.interfaceStale])
        }
    }
#endif
