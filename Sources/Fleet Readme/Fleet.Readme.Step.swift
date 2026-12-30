#if Command
    package import Fleet

    extension Fleet.Readme {
        package struct Step: Sendable, Hashable {
            package let package: Swift.String
            package let products: [Swift.String]
            package let platforms: [Swift.String]
        }
    }

    extension Fleet.Readme.Step {
        package init(readme text: Swift.String) throws(Fleet.Error) {
            var section: Swift.String?
            var fence = Fleet.Readme.Fence()
            var package: Swift.String?
            var products: [Swift.String] = []
            var traits: [Swift.String] = []
            var platforms: [Swift.String] = []
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                if fence.holds(line) { continue }
                if line.hasPrefix("## ") {
                    section = Swift.String(line)
                    continue
                }
                guard line.hasPrefix("- ") else { continue }
                switch section {
                case Fleet.Readme.Section.install.rawValue:
                    let codes = Self.codes(in: line)
                    guard let first = codes.first else { continue }
                    if first.hasPrefix(".package(") {
                        package = first
                    } else if first.hasPrefix(".product(") {
                        products.append(first)
                        for code in codes.dropFirst() where code.hasPrefix("traits: [") && code.hasSuffix("]") {
                            traits += code.dropFirst(9).dropLast().split(separator: ",").map { Swift.String($0.drop { $0 == " " }) }
                        }
                    }

                case Fleet.Readme.Section.platforms.rawValue:
                    platforms.append(Swift.String(line.dropFirst(2)))

                default:
                    break
                }
            }
            guard let package, package.hasSuffix(")") else { throw .configuration("the README has no line a user can copy to take the package") }
            var named: [Swift.String] = []
            for trait in traits where !named.contains(trait) { named.append(trait) }
            self.init(
                package: named.isEmpty ? package : "\(package.dropLast()), traits: [\(named.joined(separator: ", "))])",
                products: products,
                platforms: platforms
            )
        }

        package var takesVersion: Swift.Bool {
            !["branch:", "revision:", "path:"].contains { package.contains($0) }
        }

        package static func absent(from package: Swift.String) -> Self {
            .init(package: ".package(url: \"https://github.com/\(Fleet.organization)/\(package)\", exact: \"999.0.0\")", products: [], platforms: [])
        }

        package static func project(taking steps: [Self]) -> Swift.String {
            var newest: [Swift.String: Swift.String] = [:]
            var order: [Swift.String] = []
            for platform in steps.flatMap(\.platforms) {
                let parts = platform.split(separator: " ").map(Swift.String.init)
                guard parts.count == 2, let name = parts.first, let written = parts.last else { continue }
                let version = written.contains(".") ? written : "\(written).0"
                guard let held = newest[name] else {
                    order.append(name)
                    newest[name] = version
                    continue
                }
                if Self.numbers(held).lexicographicallyPrecedes(Self.numbers(version)) { newest[name] = version }
            }
            let named = order.compactMap { name in newest[name].map { ".\(name)(\"\($0)\")" } }.joined(separator: ", ")
            let platforms = named.isEmpty ? "" : "\n    platforms: [\(named)],"
            return """
                // swift-tools-version: 6.2
                import PackageDescription

                let package = Package(
                    name: "first",\(platforms)
                    dependencies: [
                \(steps.map { "        \($0.package)," }.joined(separator: "\n"))
                    ],
                    targets: [
                        .executableTarget(
                            name: "First",
                            dependencies: [
                \(steps.flatMap(\.products).map { "                \($0)," }.joined(separator: "\n"))
                            ]
                        )
                    ]
                )

                """
        }

        private static func numbers(_ version: Swift.String) -> [Swift.Int] { version.split(separator: ".").compactMap { Swift.Int($0) } }

        private static func codes(in line: Swift.Substring) -> [Swift.String] {
            line.split(separator: "`", omittingEmptySubsequences: false).enumerated().compactMap { index, part in
                index.isMultiple(of: 2) ? nil : Swift.String(part)
            }
        }
    }
#endif
