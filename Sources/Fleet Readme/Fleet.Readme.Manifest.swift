#if Command
    import Product_Macro
    package import Fleet
    package import Git
    import SwiftParser
    import SwiftSyntax
    internal import Package
    internal import Package_Manager_Syntax

    extension Fleet.Readme {
        @Memberwise
        package struct Manifest: Sendable, Hashable {
            @Default([])
            package let products: [Product]
            @Default([])
            package let traits: [Swift.String]
            @Default([])
            package let enabled: [Swift.String]
            @Default([])
            package let platforms: [Swift.String]
            @Default([])
            package let supports: [Swift.String]
            @Default([])
            package let sources: [Swift.String]
            @Default([:])
            package let targets: [Swift.String: Swift.String]
        }
    }

    extension Fleet.Readme.Manifest {
        private typealias Call = Package::Package.Manifest.Call

        package init(_ text: Swift.String) {
            guard let package = Call.all(in: Parser.parse(source: text)).first(where: \.isPackage) else {
                self.init()
                return
            }
            func calls(_ label: Swift.String) -> [Call] { (package.elements(label) ?? []).compactMap { Call($0) } }
            var products: [Fleet.Readme.Product] = []
            for call in calls("products") {
                guard let kind = call.factory, let name = call.text("name") else { continue }
                products.append(.init(name: name, kind: kind))
            }
            var traits: [Swift.String] = []
            var enabled: [Swift.String] = []
            for element in package.elements("traits") ?? [] {
                let call = Call(element)
                if call?.factory == "default" {
                    enabled += (call?.elements("enabledTraits") ?? []).compactMap(Call.text)
                } else if let name = call?.factory == "trait" ? call?.text("name") : Call.text(element) {
                    traits.append(name)
                }
            }
            var platforms: [Swift.String] = []
            for call in calls("platforms") {
                guard let platform = call.factory, let version = call.syntax.arguments.first?.expression
                else { continue }
                let spelled: Swift.String =
                    if let literal = Call.text(version) {
                        literal
                    } else if let member = version.as(MemberAccessExprSyntax.self)?.declName.baseName.text, member.hasPrefix("v") {
                        Swift.String(member.dropFirst().map { $0 == "_" ? "." : $0 })
                    } else {
                        version.trimmedDescription
                    }
                platforms.append("\(platform) \(spelled)")
            }
            var supports: [Swift.String] = []
            var sources: [Swift.String] = []
            var targets: [Swift.String: Swift.String] = [:]
            for call in calls("targets") {
                guard let kind = call.factory, kind == "target" || kind == "executableTarget", let name = call.text("name") else { continue }
                let path = call.text("path") ?? "Sources/\(name)"
                sources.append(path)
                targets[path] = name
                if kind == "target", name.hasSuffix("Test Support") { supports.append(path) }
            }
            self.init(products: products, traits: traits, enabled: enabled, platforms: platforms, supports: supports, sources: sources, targets: targets)
        }

        package func trait(of library: Swift.String) -> Swift.String? {
            var words = library.split(separator: " ").dropFirst()
            var suffixes: Swift.Set<Swift.String> = []
            while !words.isEmpty {
                suffixes.insert(words.joined())
                words = words.dropFirst()
            }
            return traits.filter { !enabled.contains($0) && suffixes.contains(Swift.String($0.filter { $0 != "_" })) }
                .max { $0.count < $1.count }
        }

        package var libraries: [Swift.String] { products.filter { $0.kind == "library" }.map(\.name) }

        package func counted(_ folder: Git.Path, files: [Swift.String]) -> Swift.String? {
            guard let name = targets[folder.description], !libraries.contains(name) else { return nil }
            guard files.count(where: { $0.contains("/Generated/") }) * 2 > files.count else { return nil }
            return Package::Package.Module(of: name).name
        }

        package var module: Swift.String? {
            libraries.first.map { Package::Package.Module(of: $0).name }
        }
    }
#endif
