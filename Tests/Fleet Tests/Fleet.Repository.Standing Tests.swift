#if Command
    import Git
    import Fleet
    import Fleet_Test_Support
    import Testing

    extension Fleet.Repository.Standing {
        @Suite(.instance) struct Test {
            @Test func `a row gives its class and that it is public`() {
                let standing = Fleet.Repository.Standing(.init(repository: .init(owner: "rule-codes", name: "byte"), kind: "atom"), stated: "product")
                #expect(standing == .init(kind: "atom", published: true, embedded: .every, swept: true))
            }

            @Test func `no row is not public, of the class stated`() {
                #expect(Fleet.Repository.Standing(nil, stated: "product") == .init(kind: "product", published: false))
            }

            @Test func `the sweep writes the README of a public, unarchived package repository`() {
                func swept(_ owner: Swift.String, _ name: Swift.String = "kit", visibility: Swift.String = "public", archived: Swift.Bool = false, upstream: Swift.String? = nil) -> Swift.Bool {
                    Fleet.Inventory.Row(repository: .init(owner: owner, name: name), visibility: visibility, archived: archived, upstream: upstream).swept
                }
                #expect(swept("rule-codes") && swept("rule-interfaces") && swept("rule-works"))
                #expect(swept("rule-forks", upstream: "https://github.com/a/b"))
                #expect(!swept("rule-forks"))
                #expect(!swept("rule-codes", ".github"))
                #expect(!swept("rule-codes", visibility: "private"))
                #expect(!swept("rule-codes", archived: true))
                #expect(!swept("coenttb"))
                let standing = Fleet.Repository.Standing(.init(repository: .init(owner: "rule-codes", name: "kit")), stated: "")
                #expect(standing.swept)
                #expect(Fleet.Repository.Standing(environment: { standing.environment[$0] }).swept)
            }

            @Test func `the runner reads the standing the lint hands it`() {
                let standing = Fleet.Repository.Standing(kind: "product", published: false)
                let environment = standing.environment
                #expect(Fleet.Repository.Standing(environment: { environment[$0] }) == standing)
            }

            @Test func `the runner reads a fork's upstream default traits, none included`() {
                for defaults: Swift.Set<Swift.String> in [["Clocks", "Foundation"], []] {
                    let standing = Fleet.Repository.Standing(kind: "fork", defaults: defaults)
                    let environment = standing.environment
                    #expect(Fleet.Repository.Standing(environment: { environment[$0] }) == standing)
                }
            }

            @Test func `one part of a standing is replaced and the rest stays`() {
                let standing = Fleet.Repository.Standing(
                    kind: "fork",
                    published: false,
                    platform: true,
                    layer: .joined,
                    namespaces: ["iso"],
                    neighbours: ["iso-8824", "iso-9945"]
                )
                let upstream = Fleet.Repository.Standing.Upstream(declarations: ["A"])
                let all = standing.with(defaults: ["Clocks"]).with(title: "sockets").with(upstream: upstream)
                #expect(
                    all
                        == .init(
                            kind: "fork",
                            published: false,
                            defaults: ["Clocks"],
                            platform: true,
                            layer: .joined,
                            namespaces: ["iso"],
                            neighbours: ["iso-8824", "iso-9945"],
                            title: "sockets",
                            upstream: upstream
                        )
                )
                #expect(all.fork)
                #expect(!all.product)
                #expect(Fleet.Repository.Standing(kind: "product").product)
                let environment = all.environment
                #expect(Fleet.Repository.Standing(environment: { environment[$0] }) == all.with(upstream: nil))
            }

            @Test func `a repository of the interfaces gives the words of its publication, which the runner reads`() {
                let row = Fleet.Inventory.Row(repository: .init(owner: Fleet.interfaces, name: "amazon-selling-partner"), kind: "composition")
                let standing = Fleet.Repository.Standing(row)
                #expect(standing.publication == ["amazon", "selling", "partner"])
                #expect(Fleet.Repository.Slug(owner: "acme", name: "stripe-api").publication(in: "acme") == ["stripe"])
                #expect(Fleet.Repository.Slug(owner: "rule-codes", name: "byte").publication(in: "acme") == nil)
                let environment = standing.environment
                #expect(Fleet.Repository.Standing(environment: { environment[$0] }) == standing)
            }

            @Test func `only a standard has neighbours, and a row without a class states none`() {
                let rows: [Fleet.Inventory.Row] = ["iso-9945", "iso-8824"].map { .init(repository: .init(owner: "rule-codes", name: $0), kind: "standard") }
                let inventory = Fleet.Inventory(rows: rows)
                #expect(Fleet.Repository.Standing(rows[0], in: inventory).neighbours == ["iso-8824"])
                let unstated = Fleet.Inventory.Row(repository: .init(owner: "rule-codes", name: "iso-9945"))
                #expect(Fleet.Repository.Standing(unstated, in: inventory).neighbours.isEmpty)
                #expect(Fleet.Repository.Standing(unstated).kind.isEmpty)
            }

            @Test func `a repository stands beneath byte when byte takes it, directly or not, and the runner reads it`() {
                let row = { (name: Swift.String, takes: Swift.Set<Swift.String>) in
                    Fleet.Inventory.Row(repository: .init(owner: "rule-codes", name: name), kind: "atom", takes: takes)
                }
                let rows = [
                    row("byte", ["rule-codes/bit"]), row("Bit", ["rule-codes/index"]), row("index", ["rule-codes/bit"]), row("ascii", ["rule-codes/byte"]),
                ]
                let inventory = Fleet.Inventory(rows: rows)
                #expect(inventory.foundation(of: .init(owner: "rule-codes", name: "Byte")) == ["rule-codes/bit", "rule-codes/index"])
                #expect(rows.map { Fleet.Repository.Standing($0, in: inventory).beneath } == [[], ["byte"], ["byte"], []])
                #expect(Fleet.Repository.Standing(rows[1]).beneath.isEmpty)
                let standing = Fleet.Repository.Standing(rows[1], in: inventory)
                let environment = standing.environment
                #expect(Fleet.Repository.Standing(environment: { environment[$0] }) == standing)
            }

            @Test func `a runner told nothing lints as for a public repository`() {
                #expect(Fleet.Repository.Standing(environment: { _ in nil }) == .init(kind: "", published: true))
            }

            @Test func `a platform package, as its row states, may name a platform namespace`() {
                let row = Fleet.Inventory.Row(repository: .init(owner: "rule-codes", name: "posix"), kind: "composition", platform: true)
                #expect(Fleet.Repository.Standing(row).platform)
            }

            @Test func `the holder of the role kernel may name a platform namespace, a user of it may not`() {
                let roles = Fleet.Roles(holders: ["kernel": .init(owner: "rule-codes", name: "kernel")])
                let kernel = Fleet.Inventory.Row(repository: .init(owner: "rule-codes", name: "Kernel"), kind: "composition")
                let process = Fleet.Inventory.Row(repository: .init(owner: "rule-codes", name: "process"), kind: "composition")
                #expect(Fleet.Repository.Standing(kernel, roles: roles).platform)
                #expect(!Fleet.Repository.Standing(process, roles: roles).platform)
                #expect(!Fleet.Repository.Standing(kernel).platform)
            }

            @Test func `the inventory gives the repositories whose words begin the name, and the runner reads them`() {
                let rows: [Fleet.Inventory.Row] = ["nist", "nist-sp", "nist-sp-800", "nist-sp-800-38d", "google"].map {
                    .init(repository: .init(owner: "rule-codes", name: $0), kind: "standard")
                }
                let inventory = Fleet.Inventory(rows: rows)
                let standing = Fleet.Repository.Standing(rows[3], in: inventory)
                #expect(standing.namespaces == ["nist", "nist-sp", "nist-sp-800"])
                #expect(inventory.namespaces(of: "google-robots-meta-tag") == ["google"])
                let environment = standing.environment
                #expect(Fleet.Repository.Standing(environment: { environment[$0] }) == standing)
                #expect(Fleet.Repository.Standing(rows[3]).namespaces == nil)
                #expect(standing.neighbours.isEmpty)
                #expect(inventory.neighbours(of: "nist-sp-800-90a") == ["nist-sp-800-38d"])
            }

            @Test(arguments: ["iso", "iso-publications"])
            func `a namespace is held under its old name and under its name with publications`(root: Swift.String) {
                let rows: [Fleet.Inventory.Row] = [root, "iso-9613", "iso-8824"].map {
                    .init(repository: .init(owner: "rule-codes", name: $0), kind: "standard")
                }
                let inventory = Fleet.Inventory(rows: rows)
                #expect(inventory.namespaces(of: "iso-9613-1") == ["iso", "iso-9613"])
                #expect(inventory.neighbours(of: "iso-9613-1") == ["iso-8824"])
                #expect(inventory.namespaces(of: root) == [])
                #expect(inventory.namespaces(of: "nist-sp") == [])
            }

            @Test func `a row's layer is the standing's, and the holder of the role kernel is of the layer kernel`() {
                let row = Fleet.Inventory.Row(repository: .init(owner: "rule-codes", name: "iso-9945"), kind: "standard", layer: .standard)
                #expect(Fleet.Repository.Standing(row).layer == .standard)
                #expect(Fleet.Repository.Standing(row).platform)
                let roles = Fleet.Roles(holders: ["kernel": .init(owner: "rule-codes", name: "kernel")])
                let kernel = Fleet.Inventory.Row(repository: .init(owner: "rule-codes", name: "kernel"), kind: "composition")
                #expect(Fleet.Repository.Standing(kernel, roles: roles).layer == .kernel)
                let standing = Fleet.Repository.Standing(row)
                let environment = standing.environment
                #expect(Fleet.Repository.Standing(environment: { environment[$0] }) == standing)
            }

            @Test(
                arguments: [
                    ("rule-interfaces/amazon-secrets-manager", "secretsmanager"), ("rule-interfaces/apple-app-store-connect", "appstoreconnect"),
                    ("rule-interfaces/clever-cloud-api", nil), ("rule-interfaces/amazon-s3", nil), ("rule-interfaces/x", nil),
                    ("rule-codes/file-directory-walk", nil),
                ] as [(Swift.String, Swift.String?)]
            )
            func `an interface package's publication has a title when it is several words, and the runner reads it`(
                repository: Swift.String,
                title: Swift.String?
            ) throws {
                let slug = try #require(Fleet.Repository.Slug(repository))
                let standing = Fleet.Repository.Standing(.init(repository: slug, kind: "composition"))
                #expect(standing.title == title)
                let environment = standing.environment
                #expect(Fleet.Repository.Standing(environment: { environment[$0] }) == standing)
            }

            @Test func `the runner reads that a repository is platform code`() {
                let standing = Fleet.Repository.Standing(kind: "composition", platform: true)
                let environment = standing.environment
                #expect(Fleet.Repository.Standing(environment: { environment[$0] }) == standing)
            }

            @Test(arguments: [
                ("atom", [Swift.String](), nil as Swift.String?, Fleet.Repository.Embedded.every as Fleet.Repository.Embedded?),
                ("standard", ["linux", "embedded"], nil, .every),
                ("composition", ["embedded"], "HTTP", .target("HTTP")),
                ("composition", ["linux"], nil, nil),
                ("standard", [], nil, nil),
            ])
            func `the runner reads what of a repository is built for Embedded`(
                kind: Swift.String,
                platforms: [Swift.String],
                target: Swift.String?,
                expected: Fleet.Repository.Embedded?
            ) throws {
                let slug = try #require(Fleet.Repository.Slug("rule-codes/byte"))
                let standing = Fleet.Repository.Standing(
                    .init(repository: slug, kind: kind, platforms: platforms, embeddedTarget: target)
                )
                #expect(standing.embedded == expected)
                let environment = standing.environment
                #expect(Fleet.Repository.Standing(environment: { environment[$0] }).embedded == expected)
            }
        }
    }
#endif
