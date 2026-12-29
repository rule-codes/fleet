#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Counted {
        @Memberwise
        package struct Types: Sendable {
            package var shapes: [Swift.String: Shape] = [:]
            package var protocols: [Swift.String: [Swift.String]] = [:]
            package var primaries: [Swift.String: [Swift.String]] = [:]
            package var conformances: [Conformance] = []
            package var aliases: [Swift.String: (type: Swift.String, scope: Swift.String?)] = [:]
            package var generic: [Swift.String: [Swift.String]] = [:]
            package var levels: [Swift.String: [Swift.String]] = [:]
            package var declarations: [Declaration] = []
            package var modules: [Swift.String: Swift.String] = [:]
            package var values: [Swift.String: Swift.String] = [:]
            package var shadowing: [Swift.String: Swift.String] = [:]
            package var shared: Shared = .init()
        }
    }

    extension Fleet.Counted.Types {

        func names(_ type: Swift.String) -> Swift.Bool {
            let plain = Fleet.Counted.plain(type)
            return shapes[type] != nil || shapes[plain] != nil || aliases[plain] != nil || protocols[plain] != nil
        }

        package func selected(among declarations: [Fleet.Counted.Declaration]) -> [Swift.String] {
            Swift.Set(declarations.compactMap { $0.owner.map(Fleet.Counted.plain) }).filter { path in
                guard let dot = path.firstIndex(of: ".") else { return false }
                return shapes[path] != nil && shapes[Swift.String(path[..<dot])] == nil
            }.sorted()
        }

        package func canonical(_ key: Swift.String) -> Swift.String {
            guard !key.contains("<") else { return key }
            var components = key.split(separator: ".").map(Swift.String.init)
            for _ in 0..<8 {
                guard let resolved = resolved(components) else { break }
                components = resolved
            }
            return components.joined(separator: ".")
        }

        private func resolved(_ components: [Swift.String]) -> [Swift.String]? {
            var read: [Swift.String] = []
            var rest = components[...]
            while let component = rest.popFirst() {
                read.append(component)
                let path = read.joined(separator: ".")
                guard shapes[path] == nil, let alias = aliases[Fleet.Counted.plain(path)] else { continue }
                let target = Fleet.Counted.unqualified(alias.type)
                guard Fleet.Counted.masked(target).allSatisfy({ $0.isLetter || $0.isNumber || "_.`".contains($0) }) else { continue }
                let plain = Fleet.Counted.plain(target)
                let own = Fleet.Counted.plain(path)
                guard plain != own, !plain.hasSuffix(".\(own)"), !plain.hasPrefix("\(own).") else { continue }
                var scope = alias.scope.map { Fleet.Counted.unqualified($0).split(separator: ".").map(Swift.String.init) } ?? []
                while !scope.isEmpty, !names("\(scope.joined(separator: ".")).\(target.prefix { $0 != "." })") { scope.removeLast() }
                return scope + target.split(separator: ".").map(Swift.String.init) + rest
            }
            return nil
        }

        package mutating func merge(_ other: Self) {
            shapes.merge(other.shapes) { first, _ in first }
            protocols.merge(other.protocols) { first, _ in first }
            primaries.merge(other.primaries) { first, _ in first }
            conformances += other.conformances
            aliases.merge(other.aliases) { first, _ in first }
            generic.merge(other.generic) { first, _ in first }
            levels.merge(other.levels) { first, _ in first }
            declarations += other.declarations
            modules.merge(other.modules) { first, _ in first }
            values.merge(other.values) { first, _ in first }
            shadowing.merge(other.shadowing) { first, _ in first }
        }

        package static func shadowing(in text: Swift.String, module: Swift.String) -> [Swift.String: Swift.String] {
            let names = Fleet.Counted.standardNames.intersection(Fleet.Counted.types(in: text).shapes.keys)
            return names.reduce(into: [:]) { $0[$1] = module }
        }

        package static func known(in text: Swift.String, module: Swift.String, traits: Swift.Set<Swift.String> = []) -> Self {
            var types = Fleet.Counted.types(in: text)
            let ungated = Swift.Set(Fleet.Counted.declarations(in: text))
            types.declarations = Fleet.Counted.declarations(in: text, traits: traits).map { declaration in
                var declaration = declaration
                declaration.isGated = !ungated.contains(declaration)
                declaration.module = module
                return declaration
            }
            for owner in Swift.Set(types.declarations.compactMap(\.owner)) { types.modules[Fleet.Counted.plain(owner)] = module }
            return types
        }
    }
#endif
