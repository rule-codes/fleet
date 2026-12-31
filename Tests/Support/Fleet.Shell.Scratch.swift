#if Command && !os(Windows)
    public import File_System
    public import Fleet
    public import Fleet_Shell

    extension Fleet.Shell {
        public final class Scratch {
            public let root: File.Directory

            public init(origin: Swift.String = "git@github.com:rule-codes/shop.git") throws {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-shell", key: "", suffix: "")
                root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-shell-"))
                try make("shop/.git/HEAD", "ref: refs/heads/main\n")
                try make("shop/.git/config", "[core]\n\tbare = false\n[remote \"origin\"]\n\turl = \(origin)\n\tfetch = x\n")
                try make("shop/Package.swift", Self.manifest)
                try make("shop/Sources/Shop SQL/Order.swift", "let a = 1\n")
            }

            static let manifest = """
                let package = Package(
                    name: "shop",
                    dependencies: [
                        .package(url: "https://github.com/rule-codes/SQL.git", branch: "main"),
                        // .package(path: "../gone"),
                        .package(path: "../json"),
                    ],
                    targets: [
                        .target(name: "Shop", dependencies: []),
                        .target(name: "Shop SQL", dependencies: [.product(name: "SQL", package: "sql")]),
                        .testTarget(name: "Shop Tests", dependencies: [.target(name: "Shop SQL")]),
                    ]
                )
                """

            deinit {
                do throws(File.System.Delete.Error) {
                    try root.delete.recursive()
                } catch {
                    print("the scratch folder \(root) stays: \(error)")
                }
            }
        }
    }

    extension Fleet.Shell.Scratch {
        public var package: Swift.String { root.path.description + "/shop" }

        public var shop: File.Directory { .init(root.path / "shop") }

        public var home: Swift.String { root.path.description + "/home" }

        public func make(_ path: Swift.String, _ text: Swift.String) throws {
            let file = root.path.description + "/" + path
            try File.Directory(validating: Fleet.Shell.folder(of: .init(file)).text).create.recursive()
            try File(try File.Path(file)).write.atomic(text, options: .init(durability: .none))
        }

        public func writes(_ command: Swift.String, following: Fleet.Shell.Following = .files) -> [Swift.String] {
            let shell = Fleet.Shell(home: home, following: following)
            var seen: Swift.Set<Swift.String> = []
            let written = shell.runs(command, in: shop).flatMap(shell.writes).filter { $0.manner != .removed }.map(\.path.text)
            let prefix = package + "/"
            return
                written
                .filter { $0.hasSuffix(".swift") && seen.insert($0).inserted }
                .map { $0.hasPrefix(prefix) ? Swift.String($0.dropFirst(prefix.count)) : $0 }
        }
    }
#endif
