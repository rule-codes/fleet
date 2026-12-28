#if Command
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Release {
        struct Shown: Swift.Sendable {
            let records: [Swift.String: Record]
            let modules: [Swift.String: Swift.String]
            let imports: [Swift.String: [Fleet::Fleet.Composition.Imported]]
            let takes: [Swift.String: Swift.Set<Swift.String>]
            let owners: [Swift.String: [Swift.String]]
            let generics: [Swift.String: Swift.Set<Swift.String>]
        }
    }

    extension Fleet.Application.Release.Shown {
        init(
            records: [Swift.String: Fleet.Application.Release.Record],
            modules: [Swift.String: Swift.String],
            imports: [Swift.String: [Fleet::Fleet.Composition.Imported]],
            takes: [Swift.String: Swift.Set<Swift.String>]
        ) {
            var owners: [Swift.String: Swift.Set<Swift.String>] = [:]
            var generics: [Swift.String: Swift.Set<Swift.String>] = [:]
            var modules = modules
            for (package, record) in records {
                for symbol in record.symbols {
                    if modules[symbol.module] == nil { modules[symbol.module] = package }
                    guard Fleet.Application.Release.Record.types.contains(symbol.kind) else { continue }
                    owners[symbol.name, default: []].insert(package)
                    generics[symbol.name, default: []].formUnion(symbol.generics)
                }
            }
            self.init(records: records, modules: modules, imports: imports, takes: takes, owners: owners.mapValues { $0.sorted() }, generics: generics)
        }

        static let standard: Swift.Set<Swift.String> = [
            "Actor", "AnyHashable", "Array", "ArraySlice", "Bool", "Character", "Clock", "Codable", "Collection", "Comparable", "Decodable", "Dictionary",
            "Double", "Duration", "Encodable", "Equatable", "Error", "Executor", "Float", "Hashable", "Hasher", "Identifiable", "InlineArray", "Int",
            "Iterator", "Mirror", "Mutex", "Never", "Optional", "Range", "Result", "Sendable", "Sequence", "Set", "Slice", "Span", "String", "Substring",
            "Task", "UInt", "UInt8", "Unicode", "Void",
        ]

        func exports(of package: Swift.String) -> Swift.Set<Swift.String> {
            var reached: Swift.Set<Swift.String> = []
            var next = [package]
            while let name = next.popLast() {
                for imported in imports[name] ?? [] where imported.reach == .exported {
                    guard let owner = modules[imported.module], owner != package, reached.insert(owner).inserted else { continue }
                    next.append(owner)
                }
            }
            return reached
        }

        func beneath(_ package: Swift.String) -> Swift.Set<Swift.String> {
            var reached: Swift.Set<Swift.String> = []
            var next = [package]
            while let name = next.popLast() {
                for taken in takes[name] ?? [] where reached.insert(taken).inserted { next.append(taken) }
            }
            return reached
        }

        func relation(of package: Swift.String, to taken: Swift.String) -> Fleet.Application.Release.Relation {
            guard let imports = imports[package] else { return .unread("the sources of \(package) were not read") }
            if exports(of: package).contains(taken) { return .shown("it re-exports \(taken)") }
            let opened = Swift.Set(imports.filter { $0.reach >= .shown }.compactMap { modules[$0.module] })
            let through = opened.filter { $0 == taken || exports(of: $0).contains(taken) }
            guard !through.isEmpty else { return .hidden }
            let given = exports(of: taken).union([taken])
            guard let record = records[package] else {
                return .unread("census has no interface record of \(package), which imports \(taken) publicly")
            }
            guard records[taken] != nil else { return .unread("census has no interface record of \(taken), which \(package) imports publicly") }
            let beneath = beneath(package).union([package])
            var doubt: Swift.String?
            for symbol in record.symbols {
                for (path, found) in mentions(in: symbol, of: package, among: beneath) where !given.isDisjoint(with: found) {
                    if found.count == 1, !(path.count == 1 && Self.standard.contains(path[0])) {
                        return .shown("its \(symbol.name) shows \(path.joined(separator: "."))")
                    }
                    doubt = doubt ?? "\(symbol.name) shows \(path.joined(separator: ".")), a name \(found.count == 1 ? "Swift" : found.joined(separator: ", ")) has too"
                }
                for conformance in symbol.conformances {
                    let name = conformance.split(separator: " ").first ?? ""
                    if let module = name.split(separator: ".").first, let owner = modules[Swift.String(module)], given.contains(owner) {
                        return .shown("its \(symbol.name) conforms to \(name)")
                    }
                }
            }
            return doubt.map { .unread($0) } ?? .hidden
        }

        private func mentions(
            in symbol: Fleet.Application.Release.Record.Symbol,
            of package: Swift.String,
            among beneath: Swift.Set<Swift.String>
        ) -> [(path: [Swift.String], owners: [Swift.String])] {
            func owned(_ path: [Swift.String]) -> [Swift.String] {
                (owners[path.joined(separator: ".")] ?? []).filter(beneath.contains)
            }
            var found: [(path: [Swift.String], owners: [Swift.String])] = []
            func add(_ path: [Swift.String]) {
                for length in 1...path.count {
                    let part = Swift.Array(path.prefix(length))
                    let owners = owned(part)
                    if !owners.isEmpty, !owners.contains(package) { found.append((part, owners)) }
                }
            }
            let path = symbol.path
            if !path.isEmpty { add(path) }
            let scope = Swift.Array(path.indices.map { Swift.Array(path[...$0]) }.reversed())
            let generics = scope.reduce(into: symbol.generics) { $0.formUnion(self.generics[$1.joined(separator: ".")] ?? []) }
            for chain in symbol.chains where !generics.contains(chain[0]) {
                if let inner = scope.first(where: { !owned($0 + [chain[0]]).isEmpty }) {
                    add(inner + chain)
                } else {
                    add(chain)
                }
            }
            return found
        }
    }
#endif
