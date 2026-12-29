#if Command
    internal import Fleet

    extension Fleet.CI.Canon.Gitignore {
        package enum Nested {
        }
    }

    extension Fleet.CI.Canon.Gitignore.Nested {
        package static let text = """
            .build/
            .swiftpm/
            .benchmarks/

            """

        package static let roots = ["Tests", "Benchmarks"]

        package static let leaves = ["-app", "-server", "-film", "-cli", "-web"]

        package static func isLeaf(_ name: String) -> Bool {
            leaves.contains { name.hasSuffix($0) && name.count > $0.count }
        }

        package static func policies(declarations: [String]) -> [String: String] {
            roots.reduce(into: [:]) { policies, root in
                if declarations.contains("\(root)/Package.swift") { policies["\(root)/.gitignore"] = text }
            }
        }
    }
#endif
