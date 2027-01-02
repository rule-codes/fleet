#if Command
    internal import Benchmark
    internal import Benchmark_Suite
    package import Fleet
    package import Package

    extension Fleet.Counted {
        package enum Scratch {}
    }

    extension Fleet.Counted.Scratch {
        package static let measuring = ["benchmark", "kernel"]

        private static func address(of repository: Package::Package.Name) -> Swift.String { "https://github.com/\(Fleet::Fleet.organization)/\(repository.underlying)" }

        package static func manifest(
            package: Package::Package.Name,
            libraries: [Fleet.Counted.Manifest.Library],
            traits: [Swift.String] = [],
            support: [Swift.String] = [],
            location: Swift.String? = nil,
            checkout: Swift.String? = nil,
            products: [Swift.String: [Swift.String]] = [:],
            foreign: [Swift.String: [(product: Swift.String, location: Swift.String)]] = [:]
        ) -> Swift.String {
            let counted: Benchmark.Suite.Package.Dependency =
                if location == nil, let checkout {
                    .init(checkout: checkout, traits: traits)
                } else {
                    .init(location: location ?? address(of: package), traits: traits)
                }
            return Benchmark.Suite.Package.manifest(
                name: "\(package.underlying)-allocations",
                libraries: libraries.map { .init(product: $0.product, target: $0.target, settings: $0.settings) },
                counted: counted,
                benchmark: .init(location: address(of: "benchmark")),
                kernel: .init(location: address(of: "kernel")),
                support: support,
                products: products,
                foreign: foreign
            )
        }

        package static func products(
            _ libraries: [Fleet.Counted.Manifest.Library],
            imported: [Swift.String: Swift.Set<Swift.String>]
        ) -> [Swift.String: [Swift.String]] {
            var products: [Swift.String: [Swift.String]] = [:]
            let byModule = Dictionary(grouping: libraries) { Package::Package.Module(of: $0.target).name }
            for library in libraries {
                guard let modules = imported[library.target] else { continue }
                let taken = modules.flatMap { byModule[$0] ?? [] }.filter { $0.target != library.target }.map { "\($0.product)" }
                if !taken.isEmpty { products[library.target] = Swift.Array(Swift.Set(taken)).sorted() }
            }
            return products
        }

        package static func folder(ofRemote remote: Swift.String, in checkout: Swift.String) -> Swift.String? {
            let text = Swift.String(remote.drop(while: \.isWhitespace).prefix { !$0.isNewline })
            if text.hasPrefix("file://") { return Swift.String(text.dropFirst(7)) }
            guard !text.isEmpty, !text.prefix(while: { $0 != "/" }).contains(":") else { return nil }
            return text.hasPrefix("/") ? text : "\(checkout)/\(text)"
        }

        package static func location(ofRemote remote: Swift.String) -> Swift.String? {
            var text = Swift.Substring(remote.filter { !$0.isWhitespace })
            while text.hasSuffix("/") { text = text.dropLast() }
            if text.hasSuffix(".git") { text = text.dropLast(4) }
            let parts = text.split(whereSeparator: { $0 == "/" || $0 == ":" })
            guard parts.count >= 2, let repository = parts.last, !repository.isEmpty else { return nil }
            return "https://github.com/\(parts[parts.count - 2])/\(repository)"
        }

        package static func edit(
            package: Swift.String,
            checkout: Swift.String,
            scratch: Swift.String
        ) -> (
            unedit: [Swift.String], edit: [Swift.String]
        ) {
            (
                ["swift", "package", "--package-path", scratch, "unedit", "--force", package],
                ["swift", "package", "--package-path", scratch, "edit", package, "--path", checkout]
            )
        }
    }
#endif
