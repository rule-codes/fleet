#if Command
    import Fleet
    import Fleet_Readme
    import Testing

    @Suite struct `Fleet.Readme.Contract Tests` {
        typealias Operation = Fleet.Readme.Contract.Operation

        static func operation(_ route: Swift.String, of requirement: Swift.String = "func find(id: Shop.ID) async throws") -> Operation? {
            let source = """
                extension Shop {
                    @Interface
                    struct Search {
                        protocol Interface {
                            \(requirement)
                        }
                    }
                }

                extension Shop.Search.Find: HTTP.Operation {
                    static var route: HTTP.Route<Input> {
                        .get
                        \(route)
                    }
                }
                """
            return Fleet.Readme.contracts(in: [source]).first?.operations.first
        }

        @Test(arguments: [
            (#""""#, "/"),
            (#"HTTP.Segments("a/b")"#, "/a/b"),
            (#"HTTP.Segments(["a", "b/c"])"#, "/a/b/c"),
            (#"HTTP.Target.Origin("https://a.example//")"#, "https://a.example/"),
            (#"HTTP.Target.Host("a.example")"#, "//a.example/"),
            (#"HTTP.Query.Pair("flag", "")"#, "/?flag"),
            (#"HTTP.Query.Pair("a", "1"); HTTP.Query.Pair("b", "2")"#, "/?a=1&b=2"),
            (#"HTTP.Segment.Value<Shop.Pair<A, B>>(ending: ".json")"#, "/{id}.json"),
            (#"HTTP.Segment.Value<A>(); HTTP.Segment.Value<B>()"#, "/{id}/{value}"),
            (#"let unused = 1"#, "/"),
        ])
        func `each part of a route is written in the path`(route: Swift.String, path: Swift.String) {
            #expect(Self.operation(route)?.path?.text == path)
        }

        @Test(arguments: [
            #"return .get"#, #"\.[0]"#, #"HTTP.Segments(names)"#, #"HTTP.Segments(["a", name])"#, #"HTTP.Query.Pair("a", value)"#, #"HTTP.Query.Pair("a")"#,
            #"HTTP.Segment(name)"#, #"HTTP.Segment.Value<A>(ending: suffix)"#, #""a\(name)""#, #"HTTP.Other()"#,
        ])
        func `a route with a part that cannot be read has no path`(_ route: Swift.String) {
            #expect(Self.operation(route) == .init(name: "find(id:)", method: "GET", isUnread: true))
        }

        @Test func `a parameter without a name of its own is written as it stands`() {
            #expect(Self.operation("HTTP.Segment.Value<A>()", of: "func find(_: Shop.ID)") == .init(name: "find(_:)", method: "GET", path: "/{_}"))
        }

        @Test func `an overload is named by the first label that tells it apart, or by all where none does`() {
            let source = """
                enum Shop {
                    @Interface
                    struct Items {
                        protocol Interface {
                            func get(id: A, page: B)
                            func get(id: A, size: B)
                            func put(id: A)
                            func put(id: B)
                            func callAsFunction(a: A)
                            func callAsFunction(b: B)
                            func find(_ name: A)
                            func find(_ id: B)
                            func find(to place: C)
                        }
                    }

                    @Other
                    struct Unmarked {
                        protocol Interface {
                            func get()
                        }
                    }
                }

                extension Shop.Items.GetIdPage { static var route: R { "page" } }
                extension Shop.Items.GetIdSize { static var route: R { "size" } }
                extension Shop.Items.PutId { static var route: R { "put" } }
                extension Shop.Items.A { static var route: R { "a" } }
                extension Shop.Items.B { static var route: R { "b" } }
                extension Shop.Items.FindName { static var route: R { "name" } }
                extension Shop.Items.FindId { static var route: R { "id" } }
                extension Shop.Items.FindTo { static var route: R { "to" } }
                extension Shop.Items.Get { var route: R { "instance" } }
                """
            #expect(
                Fleet.Readme.contracts(in: [source]) == [
                    .init(
                        name: "Shop.Items",
                        operations: [
                            .init(name: "get(id:page:)", path: "/page"), .init(name: "get(id:size:)", path: "/size"), .init(name: "put(id:)", path: "/put"),
                            .init(name: "put(id:)", path: "/put"), .init(name: "callAsFunction(a:)", path: "/a"), .init(name: "callAsFunction(b:)", path: "/b"),
                            .init(name: "find(_:)", path: "/name"), .init(name: "find(_:)", path: "/id"), .init(name: "find(to:)", path: "/to"),
                        ]
                    )
                ]
            )
        }

        @Test func `a route is found where its type is written with more or fewer names than the interface`() {
            func interface(_ name: Swift.String) -> Swift.String {
                "@Interface struct \(name) { protocol Interface { func get() } }"
            }
            let sources = [
                "enum Shop { \(interface("Items")) }", interface("Users"),
                #"extension Items.Get { static var route: R { "items" } }"#, #"extension Web.Users.Get { static var route: R { "users" } }"#,
                #"extension Api.Users.Get { static var route: R { "first" } }"#,
            ]
            #expect(
                Fleet.Readme.contracts(in: sources) == [
                    .init(name: "Shop.Items", operations: [.init(name: "get()", path: "/items")]),
                    .init(name: "Users", operations: [.init(name: "get()", path: "/first")]),
                ]
            )
        }
    }
#endif
