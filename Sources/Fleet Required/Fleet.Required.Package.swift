#if Command
    import Git
    import Compiler
    import Compiler_Symbol
    package import Fleet
    import Compiler_Symbol_Index
    import SwiftSyntax
    import Text

    extension Fleet.Required {
        struct Package {
            let isProduct: Swift.Bool
            let declared: [Declared]
            let facts: [Swift.String: [Swift.Int: [Fact]]]
            let holdings: [Swift.String: [Swift.Int: Holding]]
            let places: [Swift.String: Swift.String]
            let parents: [Swift.String: Swift.String]
            let requirements: Swift.Set<Swift.String>
            let refinements: [Swift.String: Swift.Set<Swift.String>]
            let named: [Swift.String: Swift.Set<Swift.String>]
            let conformances: [Swift.String: [Swift.String: Swift.String]]
            let always: [Swift.String: Swift.Set<Swift.String>]
            let witnesses: [Swift.String: Swift.Set<Swift.String>]
            let kinds: [Swift.String: Swift.String]
            let repeated: Swift.Set<Swift.String>
            let sources: [Swift.String: Swift.String]
            let live: [Swift.String: Swift.String]
            let constructible: Swift.Set<Swift.String>
            let lawful: Swift.Set<Swift.String>
            let forced: Swift.Set<Swift.String>
            let wrapping: Swift.Set<Swift.String>
            let admitted: Swift.Set<Swift.String>
            let hollow: Swift.Set<Swift.String>
            let owners: [Swift.String: [Swift.String]]
        }
    }

    extension Fleet.Required.Package {
        init(_ input: Fleet.Required.Input, laws: Fleet.Required.Laws) {
            var declared: [Declared] = []
            var parents: [Swift.String: Swift.String] = [:]
            var requirements: Swift.Set<Swift.String> = []
            var conformances: [Swift.String: [Swift.String: Swift.String]] = [:]
            var always: [Swift.String: Swift.Set<Swift.String>] = [:]
            var kinds: [Swift.String: Swift.String] = [:]
            var seen: Swift.Set<Swift.String> = []
            let names = Dictionary(
                input.graphs.flatMap(\.symbols).map { ($0.identifier, $0.name) },
                uniquingKeysWith: { first, _ in first }
            )
            let root = "file://\(input.root)/"
            let extended = Dictionary(
                input.graphs.flatMap(\.relationships).filter { $0.kind == "extensionTo" }.map { ($0.source, $0.target) },
                uniquingKeysWith: { first, _ in first }
            )
            for graph in input.graphs {
                for symbol in graph.symbols where symbol.isDeclared {
                    guard symbol.location.hasPrefix(root), case let file = Swift.String(symbol.location.dropFirst(root.count)),
                        input.sources[file] != nil, let path = Git::Git.Path(rawValue: file),
                        let line = Swift.Int(exactly: symbol.line.underlying), seen.insert(symbol.identifier).inserted
                    else { continue }
                    declared.append(.init(symbol: symbol, file: path, line: line))
                    kinds[symbol.identifier] = symbol.kind
                }
                for relationship in graph.relationships {
                    let owner = extended[relationship.source] ?? relationship.source
                    switch relationship.kind {
                    case "memberOf", "optionalRequirementOf": parents[relationship.source] = extended[relationship.target] ?? relationship.target

                    case "requirementOf":
                        parents[relationship.source] = relationship.target
                        requirements.insert(relationship.source)

                    case "conformsTo", "inheritsFrom":
                        let name = relationship.fallback.isEmpty ? names[relationship.target] ?? relationship.target : relationship.fallback
                        conformances[owner, default: [:]][relationship.target] = name
                        if relationship.requirements.isEmpty { always[owner, default: []].insert(relationship.target) }

                    default: continue
                    }
                }
            }
            let facts = input.sources.mapValues { Dictionary(grouping: Fleet.Required.facts(in: $0), by: \.line) }
            var witnesses: [Swift.String: Swift.Set<Swift.String>] = [:]
            for file in input.sources.keys {
                for occurrence in input.records[file] ?? [] where occurrence.roles.contains(.definition) {
                    for relation in occurrence.relations where relation.roles.contains(.override) {
                        witnesses[occurrence.symbol.identifier, default: []].insert(relation.symbol.identifier)
                    }
                }
            }
            var named = laws.requirements
            for symbol in declared.map(\.symbol) where requirements.contains(symbol.identifier) {
                guard let parent = parents[symbol.identifier], let name = symbol.components.last else { continue }
                named[parent, default: []].insert(name.filter { $0 != "`" })
            }
            var places: [Swift.String: Swift.String] = [:]
            var sources: [Swift.String: Swift.String] = [:]
            var live: [Swift.String: Swift.String] = [:]
            for file in input.sources.keys {
                for target in input.targets {
                    guard let path = Git::Git.Path(rawValue: file), let place = target.place(of: path) else { continue }
                    places[file] = place
                    sources[place] = file
                    if let apart = target.place(of: path, suffix: " Live Tests") { live[apart] = file }
                }
            }
            self.init(
                isProduct: input.isProduct,
                declared: declared.sorted { ($0.file, $0.line, $0.symbol.identifier) < ($1.file, $1.line, $1.symbol.identifier) },
                facts: facts,
                holdings: input.sources.mapValues { Dictionary(Fleet.Required.holdings(in: $0).map { ($0.line, $0) }, uniquingKeysWith: { first, _ in first }) },
                places: places,
                parents: parents,
                requirements: requirements,
                refinements: laws.refinements,
                named: named,
                conformances: conformances,
                always: always,
                witnesses: witnesses,
                kinds: kinds,
                repeated: Swift.Set(Dictionary(grouping: declared, by: \.symbol.name).filter { $0.value.count > 1 }.keys),
                sources: sources,
                live: live,
                constructible: Self.suffixes(of: declared.filter { Self.types.contains($0.symbol.kind) }.map(\.symbol.components)),
                lawful: laws.suites.values.reduce(into: []) { $0.formUnion($1) },
                forced: Self.forced(declared, parents: parents, facts: facts),
                wrapping: Self.wrapping(declared, parents: parents, facts: facts),
                admitted: Self.admitted(declared, in: input.sources),
                hollow: Self.hollow(declared, in: input.sources),
                owners: Dictionary(
                    declared.filter { Self.types.contains($0.symbol.kind) }.map { ($0.symbol.identifier, $0.symbol.components) },
                    uniquingKeysWith: { first, _ in first }
                )
            )
        }
    }

    extension Fleet.Required.Package {
        static func forced(
            _ declared: [Declared],
            parents: [Swift.String: Swift.String],
            facts: [Swift.String: [Swift.Int: [Fleet.Required.Fact]]]
        ) -> Swift.Set<Swift.String> {
            let members = Dictionary(grouping: declared.map(\.symbol)) { parents[$0.identifier] ?? "" }
            var found: Swift.Set<Swift.String> = []
            let enums = Dictionary(grouping: declared.filter { $0.symbol.kind == "enum" }, by: { $0.symbol.components.last })
            for type in declared.map(\.symbol) where type.kind == "enum" {
                let own = members[type.identifier] ?? []
                guard let forced = Fleet.Required.Forced(type, cases: own.filter { $0.kind == "enum.case" }) else { continue }
                found.formUnion(own.filter { $0.kind == "method" || $0.kind == "type.method" }.filter { forced.leaves(oneWay: $0) }.map(\.identifier))
                found.formUnion(own.filter { $0.kind == "method" || $0.kind == "property" }.filter { forced.gives(onlyValueOf: $0) }.map(\.identifier))
                if type.components.count == 1, enums[type.components.last]?.count == 1 {
                    found.formUnion(declared.map(\.symbol).filter { $0.kind == "func" && forced.leaves(oneValue: $0) }.map(\.identifier))
                }
            }
            return found.union(reading(declared, parents: parents, facts: facts))
        }

        static func reading(
            _ declared: [Declared],
            parents: [Swift.String: Swift.String],
            facts: [Swift.String: [Swift.Int: [Fleet.Required.Fact]]]
        ) -> Swift.Set<Swift.String> {
            let members = Dictionary(grouping: declared) { parents[$0.symbol.identifier] ?? "" }
            let types = Dictionary(declared.map { ($0.symbol.identifier, $0.symbol) }, uniquingKeysWith: { first, _ in first })
            let enums = Dictionary(grouping: declared.map(\.symbol).filter { $0.kind == "enum" }) { $0.components.map { $0.filter { $0 != "`" } } }
            let aliases = declared.filter { $0.symbol.kind == "typealias" }.map { $0.symbol.components.map { $0.filter { $0 != "`" } } }
            let fact = { (entry: Declared) in
                let name = Fleet.Required.base(entry.symbol.components.last ?? "")
                return facts[entry.file.description]?[entry.line]?.first { $0.name == name }
            }
            var found: Swift.Set<Swift.String> = []
            for entry in declared where entry.symbol.kind == "property" {
                switch fact(entry)?.reading {
                case .test: found.insert(entry.symbol.identifier)

                case .value(let subject, let branches):
                    guard let parent = parents[entry.symbol.identifier], !entry.symbol.requirements.contains(where: { $0.contains("==") }),
                        let type = declaredType(entry.symbol)
                    else { continue }
                    var held = types[parent]
                    if let subject {
                        let stored = members[parent]?.first { member in
                            member.symbol.kind == "property" && member.symbol.components.last?.filter { $0 != "`" } == subject
                        }
                        guard let stored, fact(stored)?.body == .stored, let spelled = declaredType(stored.symbol),
                            let path = Fleet.Required.Cases.nominal(spelled)?.path, let scope = types[parent]?.components
                        else { continue }
                        held = enumeration(path, in: scope, among: enums)
                    }
                    guard let held, held.kind == "enum" else { continue }
                    let clause = Fleet.Required.Forced.declaration(held.declaration, as: EnumDeclSyntax.self)?.genericParameterClause
                    let cases = Fleet.Required.Cases(
                        generics: Swift.Set(clause?.parameters.map(\.name.text) ?? []),
                        cases: members[held.identifier]?.map(\.symbol).filter { $0.kind == "enum.case" } ?? [],
                        aliases: aliases
                    )
                    if cases?.reads(branches, as: type) == true { found.insert(entry.symbol.identifier) }

                case nil: continue
                }
            }
            return found
        }

        static func wrapping(
            _ declared: [Declared],
            parents: [Swift.String: Swift.String],
            facts: [Swift.String: [Swift.Int: [Fleet.Required.Fact]]]
        ) -> Swift.Set<Swift.String> {
            let members = Dictionary(grouping: declared) { parents[$0.symbol.identifier] ?? "" }
            let types = Dictionary(declared.map { ($0.symbol.identifier, $0.symbol) }, uniquingKeysWith: { first, _ in first })
            let enums = Dictionary(grouping: declared.map(\.symbol).filter { $0.kind == "enum" }) { $0.components.map { $0.filter { $0 != "`" } } }
            let aliases = declared.filter { $0.symbol.kind == "typealias" }.map { $0.symbol.components.map { $0.filter { $0 != "`" } } }
            let fact = { (entry: Declared) in
                let name = Fleet.Required.base(entry.symbol.components.last ?? "")
                return facts[entry.file.description]?[entry.line]?.first { $0.name == name }
            }
            var found: Swift.Set<Swift.String> = []
            for entry in declared where entry.symbol.kind == "init" {
                guard let wrappings = fact(entry)?.wrappings, !wrappings.isEmpty, let parent = parents[entry.symbol.identifier],
                    let scope = types[parent]?.components
                else { continue }
                let isWrapped = wrappings.allSatisfy { wrapping in
                    let stored = members[parent]?.first { member in
                        member.symbol.kind == "property" && member.symbol.components.last?.filter { $0 != "`" } == wrapping.property
                    }
                    guard let stored, fact(stored)?.body == .stored, let spelled = declaredType(stored.symbol),
                        let path = Fleet.Required.Cases.nominal(Fleet.Required.Cases.unwrapped(spelled))?.path,
                        let held = enumeration(path, in: scope, among: enums),
                        let taken = Fleet.Required.Forced.declaration("let taken: \(wrapping.type)", as: VariableDeclSyntax.self)?
                            .bindings.first?.typeAnnotation?.type
                    else { return false }
                    let clause = Fleet.Required.Forced.declaration(held.declaration, as: EnumDeclSyntax.self)?.genericParameterClause
                    let cases = Fleet.Required.Cases(
                        generics: Swift.Set(clause?.parameters.map(\.name.text) ?? []),
                        cases: members[held.identifier]?.map(\.symbol).filter { $0.kind == "enum.case" } ?? [],
                        aliases: aliases
                    )
                    return cases?.wraps(taken, in: wrapping.name) == true
                }
                if isWrapped { found.insert(entry.symbol.identifier) }
            }
            return found
        }

        static func declaredType(_ property: Compiler.Symbol) -> TypeSyntax? {
            Fleet.Required.Forced.declaration(property.declaration, as: VariableDeclSyntax.self)?.bindings.first?.typeAnnotation?.type
        }

        static func enumeration(_ path: [Swift.String], in scope: [Swift.String], among enums: [[Swift.String]: [Compiler.Symbol]]) -> Compiler.Symbol? {
            let scope = scope.map { $0.filter { $0 != "`" } }
            for depth in stride(from: scope.count, through: 0, by: -1) {
                if let found = enums[Swift.Array(scope.prefix(depth)) + path] { return found.count == 1 ? found.first : nil }
            }
            return nil
        }

        static func admitted(_ declared: [Declared], in sources: [Swift.String: Swift.String]) -> Swift.Set<Swift.String> {
            let names = Fleet.Required.admitted(in: sources.values)
            let found = declared.filter { entry in
                entry.symbol.kind == "struct" && names.contains(entry.symbol.components.map { $0.filter { $0 != "`" } }.joined(separator: "."))
            }
            return Swift.Set(found.map(\.symbol.identifier))
        }

        static func hollow(_ declared: [Declared], in sources: [Swift.String: Swift.String]) -> Swift.Set<Swift.String> {
            let names = Fleet.Required.hollow(in: sources.values)
            var empty: [[Swift.String]] = []
            var others: [[Swift.String]] = []
            for symbol in declared.map(\.symbol) where types.contains(symbol.kind) || symbol.kind == "typealias" {
                let path = symbol.components.map { $0.filter { $0 != "`" } }
                if symbol.kind == "struct", names.contains(path.joined(separator: ".")) { empty.append(path) } else { others.append(path) }
            }
            return suffixes(of: empty).subtracting(suffixes(of: others))
        }

        func isOwed(_ symbol: Compiler.Symbol) -> Swift.Bool {
            guard symbol.access == "public" || symbol.access == "open" || isProduct && symbol.access == "package" else { return false }
            guard !symbol.spi, !symbol.availability.contains("unavailable") else { return false }
            return !symbol.components.contains { $0.hasPrefix("_") && $0.dropFirst().first?.isLetter == true }
        }

        func fact(_ entry: Declared) -> Fleet.Required.Fact? {
            let name = Fleet.Required.base(entry.symbol.components.last ?? "")
            return facts[entry.file.description]?[entry.line]?.first { $0.name == name }
        }

        func handsOverLower(_ fact: Fleet.Required.Fact) -> Swift.Bool {
            guard let handed = fact.handed else { return false }
            return !constructible.contains(handed.joined(separator: "."))
        }

        func isRestated(_ fact: Fleet.Required.Fact) -> Swift.Bool {
            switch fact.restatement {
            case .declaration: true
            case .choice: isProduct
            case nil: false
            }
        }

        func isRenaming(_ entry: Declared, _ fact: Fleet.Required.Fact) -> Swift.Bool {
            guard let named = fact.alias, named != fact.name else { return false }
            let parent = parents[entry.symbol.identifier]
            return declared.contains { other in
                guard parents[other.symbol.identifier] == parent, let last = other.symbol.components.last,
                    Fleet.Required.base(last) == named
                else { return false }
                return switch other.symbol.kind {
                case "enum.case": !last.contains("(")
                case "type.property", "var": self.fact(other)?.isFixed == true
                default: false
                }
            }
        }

        func isUnfailing(_ entry: Declared, _ fact: Fleet.Required.Fact) -> Swift.Bool {
            guard let parent = parents[entry.symbol.identifier] else { return false }
            switch fact.keeping {
            case .list:
                let names = conformance(of: entry.symbol).map { $0.name.split(separator: ".").last }
                return ["struct", "class"].contains(kinds[parent]) && !names.isEmpty && names.allSatisfy { $0 == "CaseIterable" }

            case .handover(let target, let type):
                guard entry.symbol.components.last == "init(rawValue:)" else { return false }
                return declared.contains { other in
                    guard other.symbol.components.last == target, parents[other.symbol.identifier] == parent,
                        let stored = self.fact(other), !stored.isFailable
                    else { return false }
                    return stored.keeping == .storage(type)
                }

            case .storage, nil: return false
            }
        }

        func isHollow(_ construction: Fleet.Required.Construction, in parent: Swift.String?) -> Swift.Bool {
            guard construction.isOfDeclaredType, let declared = construction.declared else { return false }
            var path = construction.built.count > declared.count ? construction.built : declared
            if path.first == "Self" {
                guard let parent, let owner = owners[parent] else { return false }
                path = owner.map { $0.filter { $0 != "`" } } + path.dropFirst()
            }
            return hollow.contains(path.joined(separator: "."))
        }

        func isThin(_ fact: Fleet.Required.Fact, in parent: Swift.String?) -> Swift.Bool {
            if handsOverLower(fact) { return true }
            guard let construction = fact.construction else { return false }
            if construction.takesNothing { return isHollow(construction, in: parent) }
            if construction.isOfDeclaredType { return true }
            return construction.isOfOpaqueType && !constructible.contains(construction.built.joined(separator: "."))
        }

        static func suffixes(of paths: [[Swift.String]]) -> Swift.Set<Swift.String> {
            var found: Swift.Set<Swift.String> = []
            for path in paths {
                let plain = path.map { $0.filter { $0 != "`" } }
                for start in plain.indices { found.insert(plain[start...].joined(separator: ".")) }
            }
            return found
        }

        func isLawful(_ identifier: Swift.String) -> Swift.Bool {
            ["s:S", "s:s"].contains(where: identifier.hasPrefix) || lawful.contains(identifier)
        }

        func throwing(_ error: Swift.String) -> Swift.Set<Swift.String> {
            guard let name = declared.first(where: { $0.symbol.identifier == error })?.symbol.components.last else { return [] }
            let found = declared.filter { entry in
                guard requirements.contains(entry.symbol.identifier),
                    let thrown = entry.symbol.declaration.firstRange(of: "throws(")
                else { return false }
                let type = entry.symbol.declaration[thrown.upperBound...].prefix { $0 != ")" }
                return type.split(separator: ".").last.map { $0 == name } == true
            }
            return Swift.Set(found.map(\.symbol.identifier))
        }

        func implementers(of need: Fleet.Required.Need) -> Swift.Set<Swift.String> {
            let wanted: Swift.Set<Swift.String> =
                switch need {
                case .use(let any): any.intersection(requirements)
                case .refusal(_, let error): throwing(error)
                default: []
                }
            guard !wanted.isEmpty else { return [] }
            let protocols = Swift.Set(wanted.compactMap { parents[$0] })
            let enclosing = Swift.Set(protocols.compactMap { parents[$0] })
            let stores = declared.filter { entry in
                let identifier = entry.symbol.identifier
                if witnesses[identifier]?.isDisjoint(with: wanted) == false { return true }
                if conformances[identifier]?.keys.contains(where: protocols.contains) == true { return true }
                return entry.symbol.kind == "init" && parents[identifier].map(enclosing.contains) == true
            }
            return Swift.Set(stores.compactMap { places[$0.file.description] })
        }

        func conformance(of symbol: Compiler.Symbol) -> [(identifier: Swift.String, name: Swift.String)] {
            let witness = symbol.identifier
            guard let type = parents[witness], kinds[type] != "protocol", let known = conformances[type] else { return [] }
            var found: [(identifier: Swift.String, name: Swift.String)] = []
            for requirement in witnesses[witness] ?? [] {
                let owner = known.filter { requirement.hasPrefix($0.key) }.max { $0.key.utf8.count < $1.key.utf8.count }
                if let owner, !found.contains(where: { $0.identifier == owner.key }) { found.append((owner.key, owner.value)) }
            }
            if found.isEmpty, let name = symbol.components.last?.filter({ $0 != "`" }), symbol.kind != "func.op" || isUniform(symbol) {
                found = known.filter { named[$0.key]?.contains(name) == true }.map { (identifier: $0.key, name: $0.value) }
            }
            let bases = found.filter { entry in
                let covered = Fleet.Required.Laws.closure(of: [entry.identifier], in: refinements)
                return !found.contains { $0.identifier != entry.identifier && covered.contains($0.identifier) }
            }
            return bases.sorted { $0.name < $1.name }
        }

        func isUniform(_ symbol: Compiler.Symbol) -> Swift.Bool {
            let signature = symbol.signature
            guard let close = signature.lastIndex(of: ")") else { return false }
            let opened = signature[..<close].drop { $0 != "(" }
            guard !opened.isEmpty else { return false }
            return Swift.Set(opened.dropFirst().split(separator: ",").map { $0.drop { $0 != ":" } }).count <= 1
        }

        func isError(_ type: Swift.String) -> Swift.Bool { always[type]?.contains("s:s5ErrorP") == true }

        func result(_ symbol: Compiler.Symbol) -> Swift.String? {
            let signature = symbol.signature
            guard let result = Fleet.Required.Suite.type(in: signature, after: ":") else { return nil }
            let reference = result.drop { $0 != "<" }.dropFirst()
            return reference.contains(">") ? Swift.String(reference.prefix { $0 != ">" }) : nil
        }

        func isRendered(_ symbol: Compiler.Symbol) -> Swift.Bool {
            if Fleet.Required.Conformance.isStatement(symbol.declaration) { return true }
            guard let type = result(symbol) else { return false }
            if conformances[type]?.values.contains(where: Fleet.Required.Conformance.isRendered) == true { return true }
            return conformances.values.contains { $0[type].map(Fleet.Required.Conformance.isRendered) == true }
        }

        func owed() -> [Fleet.Required.Owed] {
            var owed: [Fleet.Required.Owed] = []
            var constants: [Swift.String: [Declared]] = [:]
            var laws: [Swift.String: (type: Swift.String, conformance: (identifier: Swift.String, name: Swift.String), first: Declared)] = [:]
            var written: Swift.Set<Swift.String> = []
            var shown: [Swift.String: [Declared]] = [:]
            var forwarded: [Swift.String: (type: Swift.String, conformance: (identifier: Swift.String, name: Swift.String), first: Declared)] = [:]
            let holders = holders()
            for entry in declared where isOwed(entry.symbol) {
                let symbol = entry.symbol
                let parent = parents[symbol.identifier]
                switch symbol.kind {
                case "method", "type.method", "func", "func.op", "init", "property", "type.property", "var", "subscript", "type.subscript":
                    guard let fact = fact(entry), result(symbol) != "s:s5NeverO", !isUnfailing(entry, fact), !wrapping.contains(symbol.identifier) else {
                        continue
                    }
                    switch fact.body {
                    case .absent, .stored, .assigning: continue

                    case .constant where conformance(of: symbol).isEmpty:
                        guard witnesses[symbol.identifier] == nil, !handsOverLower(fact), !isRestated(fact), !fact.isEveryValue, !isRenaming(entry, fact) else {
                            continue
                        }
                        constants["\(parent ?? "")\n\(entry.file)", default: []].append(entry)

                    case .written, .constant:
                        let conformances = conformance(of: symbol)
                        let isThin = isThin(fact, in: parent)
                        let shared = conformances.filter { entry in
                            switch Fleet.Required.Conformance.kind(of: entry.name) {
                            case .example: false
                            case .law: isLawful(entry.identifier)
                            case .snapshot: !isThin
                            case .trip: entry.identifier != "s:SY" || !admitted.contains(parent ?? "")
                            case .refusal: true
                            }
                        }
                        if let parts = fact.parts, !parts.contains(where: constructible.contains), !shared.isEmpty,
                            shared.allSatisfy({ Fleet.Required.Conformance.kind(of: $0.name) == .law })
                        {
                            continue
                        }
                        if let parent, !shared.isEmpty, let held = holders[parent], held.name == fact.forwarded,
                            shared.allSatisfy({ held.conformances.contains($0.identifier) })
                        {
                            for conformance in shared { forwarded["\(parent)\n\(conformance.identifier)"] = (parent, conformance, entry) }
                            continue
                        }
                        if let parent, !shared.isEmpty {
                            for conformance in shared {
                                let key = "\(parent)\n\(conformance.identifier)"
                                written.insert(key)
                                if laws[key] == nil { laws[key] = (parent, conformance, entry) }
                            }
                            continue
                        }
                        let isUnlawful = conformances.contains { entry in
                            Fleet.Required.Conformance.kind(of: entry.name) == .law && !isLawful(entry.identifier)
                        }
                        let isProven = isProduct && symbol.access == "package" && fact.delegation == .filtering
                        if isThin || isUnlawful && fact.delegation != nil || fact.delegation == .forwarding || isProven { continue }
                        if let parent, isUnlawful, fact.name == "body" {
                            owed.append(.init(spelled(symbol), .example, .type(parent), ", through the type", file: entry.file, line: entry.line))
                            continue
                        }
                        if isRendered(symbol) {
                            shown["\(parent ?? "")\n\(entry.file)\n\(fact.name)", default: []].append(entry)
                            continue
                        }
                        if fact.isLiteral || fact.isHandover || fact.isEveryValue || isRestated(fact) || isRenaming(entry, fact) { continue }
                        if forced.contains(symbol.identifier) { continue }
                        owed += single(entry, fact: fact, requirements: conformances.isEmpty ? [] : witnesses[symbol.identifier] ?? [])
                    }

                case "deinit":
                    guard let parent, fact(entry)?.body == .written else { continue }
                    owed.append(.init(symbol.name, .example, .type(parent), ", by the effect it has", file: entry.file, line: entry.line))

                case "macro":
                    owed.append(.init(symbol.name, .example, .use([symbol.identifier]), file: entry.file, line: entry.line))

                case "enum.case":
                    guard let parent, isError(parent) else { continue }
                    owed.append(
                        .init(
                            symbol.name,
                            .refusal,
                            .refusal(symbol.identifier, error: parent),
                            "make a call fail with \(symbol.name) and expect that case",
                            file: entry.file,
                            line: entry.line
                        )
                    )

                default: continue
                }
            }
            for entry in declared where entry.symbol.kind == "enum" && isOwed(entry.symbol) {
                let type = entry.symbol.identifier
                let known = conformances[type] ?? [:]
                let raw = known["s:SY"] != nil && !written.contains("\(type)\ns:SY")
                let ordered = known["s:SL"] != nil && !written.contains("\(type)\ns:SL")
                let cases = Swift.Set(declared.filter { $0.symbol.kind == "enum.case" && parents[$0.symbol.identifier] == type }.map(\.symbol.identifier))
                guard raw || ordered, !cases.isEmpty else { continue }
                let detail = raw ? "all its cases and raw values" : "all its cases, in order,"
                owed.append(.init(entry.symbol.name, .snapshot, .all(cases, listed: type), detail, file: entry.file, line: entry.line))
            }
            owed += constants.values.compactMap { entries in
                entries.first.map { first in
                    let owner = first.symbol.components.dropLast().joined(separator: ".")
                    let names = entries.compactMap(\.symbol.components.last).joined(separator: ", ")
                    let needed = Swift.Set(entries.map(\.symbol.identifier))
                    let name = "\(owner.isEmpty ? "" : owner + ": ")\(names)"
                    return .init(name, .snapshot, .all(needed, listed: nil), "all these constants", file: first.file, line: first.line)
                }
            }
            if !isProduct {
                owed += shown.values.compactMap { entries in
                    entries.first.map { first in
                        let any = Swift.Set(entries.map(\.symbol.identifier))
                        return .init(first.symbol.name, .snapshot, .shown(any), first.symbol.name, file: first.file, line: first.line)
                    }
                }
            }
            let asked = Dictionary(grouping: laws.values, by: \.type).mapValues { Swift.Set($0.map(\.conformance.identifier)) }
            for (key, law) in forwarded.sorted(by: { $0.key < $1.key }) {
                let refined = Fleet.Required.Holding.refined[law.conformance.identifier] ?? []
                if !refined.isDisjoint(with: asked[law.type] ?? []), laws[key] == nil { laws[key] = law }
            }
            var pictured: Swift.Set<Swift.String> = []
            for law in laws.values.sorted(by: { $0.conformance.name < $1.conformance.name }) {
                let first = law.first
                if Fleet.Required.Conformance.kind(of: law.conformance.name) == .snapshot, !pictured.insert(law.type).inserted { continue }
                let owner = first.symbol.components.dropLast().joined(separator: ".")
                let name = "\(owner): \(law.conformance.name)"
                let kind = Fleet.Required.Conformance.kind(of: law.conformance.name)
                if kind == .snapshot, isProduct { continue }
                let need: Fleet.Required.Need =
                    switch kind {
                    case .trip: .trip(type: law.type, conformance: law.conformance.identifier)
                    case .snapshot: .shown([law.type])
                    case .example, .law, .refusal: .law(type: law.type, conformance: law.conformance.identifier)
                    }
                let detail = kind == .snapshot ? owner : " of \(law.conformance.name) for \(owner)"
                owed.append(.init(name, kind, need, detail, file: first.file, line: first.line))
            }
            return owed.sorted { ($0.file, $0.line, $0.declaration, $0.kind.spelled) < ($1.file, $1.line, $1.declaration, $1.kind.spelled) }
        }

        func spelled(_ symbol: Compiler.Symbol) -> Swift.String {
            guard repeated.contains(symbol.name), !symbol.requirements.isEmpty else { return symbol.name }
            return "\(symbol.name) where \(symbol.requirements.joined(separator: ", "))"
        }

        func single(_ entry: Declared, fact: Fleet.Required.Fact, requirements: Swift.Set<Swift.String>) -> [Fleet.Required.Owed] {
            let symbol = entry.symbol
            let uses = requirements.union([symbol.identifier])
            let name = spelled(symbol)
            var owed: [Fleet.Required.Owed] = [
                .init(
                    name,
                    .example,
                    fact.isSettable ? .set(symbol.identifier) : .use(uses),
                    fact.isSettable ? ", and set it and read it back" : "",
                    file: entry.file,
                    line: entry.line
                )
            ]
            if fact.isFailable {
                owed.append(
                    .init(name, .refusal, .absent(symbol.identifier), "give it an input it refuses and expect nil", file: entry.file, line: entry.line)
                )
            }
            return owed
        }
    }

    extension Fleet.Required.Package {
        func refers(_ test: Fleet.Required.Test, to type: Swift.String) -> Swift.Bool {
            if test.uses.contains(type) { return true }
            let isOwn = kinds[type] != nil
            return test.uses.contains { parents[$0] == type || isOwn && $0.hasPrefix(type) }
        }

        func enclosing(_ type: Swift.String) -> [Swift.String] {
            var found = [type]
            var last = type
            while let next = parents[last], !found.contains(next) {
                found.append(next)
                last = next
            }
            return found
        }

        func covers(_ test: Fleet.Required.Test, _ type: Swift.String, _ conformance: Swift.String, laws: Fleet.Required.Laws) -> Swift.Bool {
            let iterators = ["s:St": "s:ST", "s:ScI": "s:Sci"]
            let covering = test.uses.compactMap { laws.suites[$0] }
            if covering.contains(where: { $0.contains(conformance) }), refers(test, to: type) { return true }
            guard let sequence = iterators[conformance], covering.contains(where: { $0.contains(sequence) }) else { return false }
            return enclosing(type).contains { refers(test, to: $0) }
        }

        func meets(_ need: Fleet.Required.Need, _ test: Fleet.Required.Test, laws: Fleet.Required.Laws) -> Swift.Bool {
            switch need {
            case .use(let any): return !any.isDisjoint(with: test.uses)
            case .set(let one): return test.uses.contains(one) && test.writes.contains(one)
            case .type(let type): return refers(test, to: type)
            case .absent(let one): return test.uses.contains(one) && test.refuses

            case .all(let every, let listed):
                if every.isSubset(of: test.uses) { return true }
                guard let listed else { return false }
                return test.words.contains("allCases") && refers(test, to: listed)

            case .refusal(let one, let error):
                guard test.uses.contains(one) else { return false }
                return !failing(test, error: error).isEmpty

            case .law(let type, let conformance): return covers(test, type, conformance, laws: laws)

            case .trip(let type, let conformance):
                if covers(test, type, conformance, laws: laws) { return true }
                guard refers(test, to: type) else { return false }
                return !test.words.isDisjoint(with: Self.out) && !test.words.isDisjoint(with: Self.back)

            case .shown(let any): return test.compares && any.contains { test.uses.contains($0) || kinds[$0] != nil && refers(test, to: $0) }
            }
        }

        static let out: Swift.Set<Swift.String> = ["encode", "encoded", "serialize", "serialized", "print", "rawValue", "description"]
        static let back: Swift.Set<Swift.String> = ["decode", "decoded", "parse", "parsed", "init"]

        func failing(_ test: Fleet.Required.Test, error: Swift.String) -> [Swift.String] {
            let throwing = declared.filter {
                $0.symbol.signature.firstRange(of: "throws") != nil && test.uses.contains($0.symbol.identifier)
                    && parents[$0.symbol.identifier] != error
            }
            if !throwing.isEmpty { return throwing.map(\.file.rawValue) }
            let outside = test.uses.contains { identifier in
                Fleet.Required.Suite.isCandidate(identifier) && kinds[identifier] == nil && !identifier.hasPrefix(error)
                    && identifier.last.map { "FZcp".contains($0) } == true
            }
            return outside ? [""] : []
        }

        func homes(of owed: Fleet.Required.Owed) -> (Fleet.Required.Test) -> Swift.Bool {
            let implementing = implementers(of: owed.need)
            let place = places[owed.file.description]
            let apart = live.filter { $0.value == owed.file.description }.map(\.key)
            return { test in
                if test.file.description == place || apart.contains(test.file.description) || implementing.contains(test.file.description) { return true }
                guard case .refusal(_, let error) = owed.need else { return false }
                return failing(test, error: error).contains { places[$0] == test.file.description }
            }
        }

        func strays(_ tests: [Fleet.Required.Test], meeting: Swift.Set<Fleet.Required.Test>) -> [Fleet.Required.Stray] {
            let byFile = Dictionary(grouping: declared, by: \.file).mapValues { Swift.Set($0.map(\.symbol.identifier)) }
            return tests.compactMap { test in
                if meeting.contains(test) { return nil }
                if test.file.components.dropFirst().first?.hasSuffix(" Journeys") == true { return nil }
                guard let source = sources[test.file.description] ?? live[test.file.description] else { return .init(test: test, source: nil) }
                let own = Git::Git.Path(rawValue: source).flatMap { byFile[$0] } ?? []
                if !own.isDisjoint(with: test.uses) { return nil }
                let made = test.uses.contains { used in kinds[used] == nil && own.contains { kinds[$0].map(Self.types.contains) == true && used.hasPrefix($0) } }
                return made ? nil : .init(test: test, source: source)
            }
        }

        static let types: Swift.Set<Swift.String> = ["struct", "enum", "class", "protocol"]
    }

    extension Fleet.Required.Package {
        func holders() -> [Swift.String: (name: Swift.String, conformances: Swift.Set<Swift.String>)] {
            let nominal = Dictionary(grouping: declared.map(\.symbol).filter { ["struct", "enum", "class"].contains($0.kind) }) {
                $0.components.map { $0.filter { $0 != "`" } }
            }
            var found: [Swift.String: (name: Swift.String, conformances: Swift.Set<Swift.String>)] = [:]
            for entry in declared where entry.symbol.kind == "struct" {
                guard let held = holdings[entry.file.description]?[entry.line] else { continue }
                found[entry.symbol.identifier] = (held.name, conformances(of: held, in: entry.symbol.components, among: nominal))
            }
            return found
        }

        func conformances(
            of held: Fleet.Required.Holding,
            in scope: [Swift.String],
            among nominal: [[Swift.String]: [Compiler.Symbol]]
        ) -> Swift.Set<Swift.String> {
            guard let path = Fleet.Required.Cases.nominal(held.type)?.path else { return [] }
            if let type = Self.enumeration(path, in: scope, among: nominal) { return always[type.identifier] ?? [] }
            guard path.count == 1, let name = path.first, let known = Fleet.Required.Holding.library(name) else { return [] }
            let isSugar = held.type.is(ArrayTypeSyntax.self) || held.type.is(DictionaryTypeSyntax.self)
            return isSugar || !constructible.contains(name) ? known : []
        }
    }
#endif
