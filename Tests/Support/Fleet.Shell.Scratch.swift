#if Command && !os(Windows)
    package import File_System
    package import Fleet
    package import Fleet_Shell

    extension Fleet.Shell {
        package final class Scratch {
            package let root: File.Directory

            package init(origin: Swift.String = "git@github.com:rule-codes/shop.git") throws {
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
        package var package: Swift.String { root.path.description + "/shop" }

        package var shop: File.Directory { .init(root.path / "shop") }

        package var home: Swift.String { root.path.description + "/home" }

        package func make(_ path: Swift.String, _ text: Swift.String) throws {
            let file = root.path.description + "/" + path
            try File.Directory(validating: Fleet.Shell.folder(of: file)).create.recursive()
            try File(try File.Path(file)).write.atomic(text, options: .init(durability: .none))
        }

        package func writes(_ command: Swift.String, following: Fleet.Shell.Following = .files) -> [Swift.String] {
            let shell = Fleet.Shell(home: home, following: following)
            var seen: Swift.Set<Swift.String> = []
            return shell.runs(command, in: shop).flatMap(shell.writes)
                .filter { $0.manner != .removed && $0.path.hasSuffix(".swift") && seen.insert($0.path).inserted }
                .map { $0.path.hasPrefix(package + "/") ? Swift.String($0.path.dropFirst(package.count + 1)) : $0.path }
        }
    }
#endif
