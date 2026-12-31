#if Command
    package import Fleet
    internal import Package_Manager_Syntax
    internal import SwiftParser

    extension Fleet.Fork.Eval {
        package enum Harness: Swift.Sendable, Swift.Hashable {
            case benchmark
            case collections
            case plain
        }
    }

    extension Fleet.Fork.Eval.Harness {
        package static func found(in manifest: Swift.String) -> (harness: Fleet.Fork.Eval.Harness, targets: [Swift.String])? {
            let finder = Finder(in: manifest)
            let using = finder.found.filter { $0.products.contains("Benchmark") }
            if !using.isEmpty { return (.benchmark, using.map(\.name)) }
            let collections = finder.packages.contains { $0.hasSuffix("/swift-collections-benchmark") }
            let named = finder.found.filter { $0.name.lowercased().contains("benchmark") || $0.path.hasPrefix("Benchmarks") }
            if named.isEmpty { return nil }
            return (collections ? .collections : .plain, named.map(\.name))
        }

        package static func packages(in manifest: Swift.String) -> [Swift.String] {
            Finder(in: manifest).packages
        }

        package static func raised(_ manifest: Swift.String) -> Swift.String {
            guard let found = manifest.firstRange(of: ".macOS(") else { return manifest }
            let stated = manifest[found.upperBound...]
            let version = stated.prefix { $0 != ")" }
            var rest = stated.dropFirst(version.count)
            if version.contains("(") { rest = rest.dropFirst().drop { $0 != ")" } }
            return rest.isEmpty ? manifest : "\(manifest[..<found.upperBound])\"\(Self.floor)\"\(rest)"
        }

        static let floor = "15.0"

        package static func tasks(_ listed: Swift.String, of sources: [Swift.String]) -> [Swift.String] {
            var declared: Swift.Set<Swift.String> = []
            for source in sources {
                let words = source.split { !($0.isLetter || $0.isNumber || $0 == "_") }
                for (word, next) in zip(words, words.dropFirst()) where ["struct", "class", "enum", "actor"].contains(word) {
                    declared.insert(Swift.String(next))
                }
            }
            return listed.split(separator: "\n").map(Swift.String.init).filter { task in
                declared.contains(Swift.String(task.prefix { $0.isLetter || $0.isNumber || $0 == "_" }))
            }
        }
    }

    private struct Finder {
        var found: [(name: Swift.String, path: Swift.String, products: [Swift.String])] = []
        var packages: [Swift.String] = []

        init(in manifest: Swift.String) {
            for call in Package.Manifest.Call.all(in: Parser.parse(source: manifest)) {
                switch call.factory {
                case "package":
                    guard let url = call.text("url") else { continue }
                    packages.append(url.hasSuffix(".git") ? Swift.String(url.dropLast(4)) : url)

                case "executableTarget":
                    guard let name = call.text("name") else { continue }
                    let products = Package.Manifest.Call.all(in: call.syntax).filter { $0.factory == "product" }.compactMap { $0.text("name") }
                    found.append((name, call.text("path") ?? "", products))

                default: continue
                }
            }
        }
    }
#endif
