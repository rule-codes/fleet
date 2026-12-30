#if Command
    package import Fleet

    extension Fleet.Trap {
        package struct Index {
            var declarations: [Swift.String: Declaration] = [:]
            var spellings: [Swift.String: Swift.Set<Swift.String>] = [:]
            var conformers: [Swift.String: Swift.Set<Swift.String>] = [:]
            var taken: [Swift.String: [Swift.String]] = [:]
            var spelled: [Swift.String: Swift.String] = [:]
            var named: [Swift.String: Swift.Set<Swift.String>] = [:]
            var overridden: Swift.Set<Swift.String> = []
            var overriding: [Swift.String: Swift.Set<Swift.String>] = [:]
            var counters: Swift.Set<Swift.String> = []
            var free: Swift.Set<Swift.String> = []
            var empty: Swift.Set<Swift.String> = []
            var handed: Swift.Set<Swift.String> = []
            var wrapping: Swift.Set<Swift.String> = []
            var summaries: [Swift.String: Summary] = [:]
            var bodied: Swift.Set<Swift.String> = []
            var stored: Swift.Set<Swift.String> = []
            var fixed: Swift.Set<Swift.String> = []
            var sole: Swift.Set<Swift.String> = []
            var protocols: Swift.Set<Swift.String> = []
            var fractions: Swift.Set<Swift.String> = ["s:SF", "s:SB"]
            var hidden: Swift.Set<Swift.String> = []
            var numbers: Swift.Set<Swift.String> = []
            var structures: Swift.Set<Swift.String> = []
            var floors: Swift.Set<Swift.String> = []
            var caps: [Cap] = []
            var starts: [Swift.String: Interval] = [:]
            var constants: [Swift.String: Interval] = [:]
            var moments: Swift.Set<Swift.String> = []
            var requirements: Swift.Set<Swift.String> = []
            var closed: [Swift.String: [Swift.String]] = [:]
            var entries: [Swift.String: Entry] = [:]
            var shims: Swift.Set<Swift.String> = []

            package init() {}
        }
    }

    extension Fleet.Trap.Index {
        func fractions(in demands: [Swift.String: Swift.Set<Swift.String>]) -> Swift.Set<Swift.String> {
            .init(demands.filter { !$0.value.isDisjoint(with: fractions) }.keys.map(Fleet.Trap.Handed.unmarked))
        }

        func witnesses(of requirement: Swift.String, on type: Swift.String) -> [Swift.String] {
            guard let name = spelled[requirement] else { return declarations[requirement].map { witnesses($0.name, on: type) } ?? [] }
            return alike(requirement, Self.members(Fleet.Trap.every(name, of: spellings), of: type)).sorted()
        }

        func witnesses(_ name: Swift.String, on type: Swift.String) -> [Swift.String] { Self.members(Fleet.Trap.every(name, of: named), of: type).sorted() }

        private func alike(_ requirement: Swift.String, _ members: [Swift.String]) -> [Swift.String] {
            let same = members.filter { taken[$0] == taken[requirement] }
            return same.isEmpty ? members : same
        }

        private static func members(_ usrs: Swift.Set<Swift.String>, of type: Swift.String) -> [Swift.String] {
            guard type.hasPrefix("$s") else { return [] }
            var mangled = type.dropFirst(2)
            while let last = mangled.last, last == "D" || last == "z" || last == "m" { mangled = mangled.dropLast() }
            if mangled == "x" || mangled.hasPrefix("q") || mangled.hasSuffix("_p") || mangled.contains("Qz") || mangled.contains("Qy") { return [] }
            for marker in ["Vy", "Oy", "Cy"] {
                if let bound = mangled.firstRange(of: marker) { mangled = mangled.dropLast(mangled[bound.lowerBound...].dropFirst().count) }
            }
            let prefix = "s:\(mangled)"
            return usrs.filter { $0.hasPrefix(prefix) }
        }

        private struct Scope {
            var protocolMembers = false
            var hiddenProtocol = false
            var overridableClass = false
            var openClass = false
            var hidden = false
        }

        package mutating func add(_ tree: Fleet.Trap.Node, module: Swift.String, own: Swift.Bool) {
            add(tree.all("items"), module: module, own: own, in: .init())
        }

        private mutating func add(_ nodes: [Fleet.Trap.Node], module: Swift.String, own: Swift.Bool, in scope: Scope) {
            for node in nodes {
                if let type = node.texts["extended_type"].map({ "s:\(Self.nominal($0))" }) ?? node.texts["usr"] {
                    for one in node.conforms { conformers[one, default: []].insert(type) }
                }
                let hidden = scope.hidden || hides(node)
                if hidden, node.kind != "extension_decl", let usr = node.texts["usr"] { self.hidden.insert(usr) }
                switch node.kind {
                case "struct_decl", "enum_decl", "extension_decl":
                    add(node.all("members"), module: module, own: own, in: .init(hidden: hidden))

                case "class_decl":
                    var inner = Scope(hidden: hidden)
                    inner.overridableClass = !node.flags.contains("final")
                    inner.openClass = node.texts["access"] == "open"
                    add(node.all("members"), module: module, own: own, in: inner)

                case "protocol":
                    if let usr = node.texts["usr"] {
                        protocols.insert(usr)
                        if !node.refines.isDisjoint(with: fractions) { fractions.insert(usr) }
                    }
                    add(node.all("members"), module: module, own: own, in: .init(protocolMembers: true, hiddenProtocol: !Self.visible(node), hidden: hidden))

                case "func_decl", "constructor_decl", "var_decl", "subscript_decl", "accessor_decl", "enum_element_decl":
                    let accessors = node.kind == "var_decl" || node.kind == "subscript_decl" ? node.all("accessors") : []
                    for one in [node] + accessors {
                        if let usr = one.texts["usr"] { record(one, usr: usr, module: module, own: own, in: scope) }
                    }

                default:
                    continue
                }
            }
        }

        func hides(_ node: Fleet.Trap.Node) -> Swift.Bool {
            switch node.kind {
            case "extension_decl": hidden.contains("s:\(Self.nominal(node.text("extended_type")))")
            case "struct_decl", "enum_decl", "class_decl", "protocol": !["public", "open"].contains(node.text("access")) || hidden.contains(node.text("usr"))
            default: false
            }
        }

        func members(witnessing requirement: Swift.String) -> [Swift.String] {
            if spelled[requirement] != nil { return conformers(of: requirement) }
            guard let name = declarations[requirement]?.name else { return [] }
            let owners = protocols.filter { requirement.hasPrefix($0) }
            let types = owners.reduce(into: owners) { $0.formUnion(Fleet.Trap.every($1, of: conformers)) }
            return Fleet.Trap.every(name, of: named).filter { member in types.contains { member.hasPrefix($0) } }.sorted()
        }

        func members(named name: Swift.String, answering usr: Swift.String) -> [Swift.String] {
            let types = conformers.reduce(into: Swift.Set<Swift.String>()) { types, one in
                if !protocols.contains(one.key), usr.hasPrefix(one.key), usr.dropFirst(one.key.count).first != "s" { types.formUnion(one.value) }
            }
            return types.isEmpty ? [] : Fleet.Trap.every(name, of: named).filter { member in types.contains { member.hasPrefix($0) } }
        }

        static func nominal(_ type: Swift.String) -> Swift.Substring {
            var name = type.dropFirst(2)
            if name.hasSuffix("D") { name = name.dropLast() }
            for marker in ["Vy", "Oy", "Cy"] {
                if let bound = name.firstRange(of: marker) { name = name.dropLast(name[bound.lowerBound...].dropFirst().count) }
            }
            return name
        }

        func conformers(of requirement: Swift.String) -> [Swift.String] {
            guard let name = spelled[requirement], let known = spellings[name] else { return [] }
            let owners = protocols.filter { requirement.hasPrefix($0) }
            let types = owners.reduce(into: owners) { $0.formUnion(Fleet.Trap.every($1, of: conformers)) }
            return types.flatMap { type in alike(requirement, known.filter { $0.hasPrefix(type) }) }.sorted()
        }

        private static func visible(_ node: Fleet.Trap.Node) -> Swift.Bool {
            ["public", "package", "open"].contains(node.text("access"))
        }

        private mutating func record(_ node: Fleet.Trap.Node, usr: Swift.String, module: Swift.String, own: Swift.Bool, in scope: Scope) {
            var declaration = Fleet.Trap.Declaration(usr: usr, name: node.name, module: module, own: own)
            declaration.requirement = scope.protocolMembers
            declaration.hiddenProtocol = scope.hiddenProtocol
            declaration.opened = scope.openClass && node.texts["access"] == "open"
            declaration.parameters = Self.parameters(node)
            let final = node.flags.contains("final") || node.texts["access"] == "private" || node.kind == "constructor_decl"
            declaration.overridable = scope.overridableClass && !final && (scope.openClass || node.texts["access"] == "open")
            if scope.overridableClass, !final, overridden.contains(node.name) { declaration.overridable = true }
            declaration.unowned = node.all("attrs").contains { $0.kind == "reference_ownership_attr" && $0.flags.contains("unowned") }
            declarations[usr] = declaration
            if let base = node.texts["override"] { overriding[base, default: []].insert(usr) }
            if node.texts["readImpl"] == "stored" { stored.insert(usr) }
            if node.flags.contains("let") { fixed.insert(usr) }
            if !node.implicit, node["body"] != nil || node.all("accessors").contains(where: { !$0.implicit && $0["body"] != nil }) { bodied.insert(usr) }
            if node.kind == "func_decl" || node.kind == "subscript_decl" || node.kind == "constructor_decl" {
                spelled[usr] = Self.spelled(node)
                taken[usr] = (node.kind == "subscript_decl" ? [node] : node.parameters).map { $0.text("interface_type") }
                if !scope.protocolMembers { spellings[Self.spelled(node), default: []].insert(usr) }
            }
            if !scope.protocolMembers, node.kind != "accessor_decl" { named[node.name, default: []].insert(usr) }
            if node.all("attrs").contains(where: { $0.kind == "override_attr" }) { overridden.insert(node.name) }
        }
    }
#endif
