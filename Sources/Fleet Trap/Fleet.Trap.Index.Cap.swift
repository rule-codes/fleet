#if Command
    internal import Fleet

    extension Fleet.Trap.Index {
        struct Cap: Hashable {
            let owner: Swift.String
            let name: Swift.String
            let low: Swift.String
            let high: Swift.String
            let relation: Fleet.Trap.Relation
        }

        func owner(of usr: Swift.String) -> Swift.String? {
            var rest = usr[...]
            while let last = rest.popLast() {
                guard last == "V" || last == "C" else { continue }
                let owner = "\(rest)\(last)"
                if structures.contains(owner) { return owner }
            }
            return nil
        }

        mutating func suppose(_ trees: [Fleet.Trap.Node]) {
            var decoded: Swift.Set<Swift.String> = []
            func types(_ node: Fleet.Trap.Node, _ body: (Fleet.Trap.Node) -> Void) {
                body(node)
                for child in node.all("items") + node.all("members") { types(child, body) }
            }
            for tree in trees {
                types(tree) { node in
                    if node.conforms.contains("s:Se") { decoded.insert(node.texts["extended_type"] ?? node.text("usr")) }
                }
            }
            for tree in trees {
                values(of: tree.all("items"))
                types(tree) { node in if ["enum_decl", "extension_decl"].contains(node.kind) { values(of: node.all("members")) } }
            }
            for tree in trees {
                var found: [Fleet.Trap.Node] = []
                types(tree) { node in if ["struct_decl", "class_decl"].contains(node.kind) { found.append(node) } }
                for node in found { if let owner = node.texts["usr"] { fields(of: node, owner: owner, decoded: decoded) } }
            }
        }

        static func spelled(_ node: Fleet.Trap.Node) -> Swift.String {
            "\(node.name)(\(node["name"]?.texts["args"] ?? ""))"
        }

        private static func custom(_ node: Fleet.Trap.Node) -> Swift.Bool {
            node.all("attrs").contains { $0.kind == "custom_attr" }
        }

        private static func sealed(_ node: Fleet.Trap.Node) -> Swift.Bool {
            if node.flags.contains("let") { return true }
            return node.all("accessors").filter { $0.flags.contains("set") }.prefix(1)
                .contains { ["internal", "private", "fileprivate"].contains($0.text("access")) }
        }

        private mutating func fields(of node: Fleet.Trap.Node, owner: Swift.String, decoded: Swift.Set<Swift.String>) {
            structures.insert(owner)
            let members = node.all("members")
            let before = [nil] + members.map(Swift.Optional.some)
            let fields = zip(before, members).filter { $1.kind == "var_decl" && $1.texts["readImpl"] == "stored" }
            let single = fields.filter { !$1.flags.contains("static") }
            if node.kind == "struct_decl", single.count == 1, let one = single.first?.1, let usr = one.texts["usr"],
                one.texts["readWriteImpl"].map({ $0 == "stored" }) ?? true
            {
                sole.insert(usr)
                if numeric(one.text("interface_type")) { numbers.insert(owner) }
            }
            for (binding, member) in fields where member.flags.contains("let") {
                if let usr = member.texts["usr"], let value = binding.flatMap(Self.initial) { constants[usr] = value }
            }
            let mangled = "$s\(owner.dropFirst(2))"
            let coded = decoded.contains { $0 == owner || $0.hasPrefix(mangled) }
            guard !Self.custom(node), !coded else { return }
            let given = Swift.Set(members.filter { $0.kind == "constructor_decl" && $0.implicit }.flatMap(Self.parameters))
            for (binding, member) in fields where !given.contains(member.name) { keep(moment: member, binding) }
            var lows: [(name: Swift.String, usr: Swift.String)] = []
            for (binding, member) in single {
                guard let usr = member.texts["usr"], Self.sealed(member), !Self.custom(member), !given.contains(member.name),
                    let type = Fleet.Trap.Interval.of(type: member.text("interface_type"))
                else { continue }
                let entry = binding?["pattern_entries"]
                let started = entry.flatMap { $0["processed_init"] ?? $0["original_init"] } != nil
                let start = binding.flatMap(Self.initial)
                guard !started || start.map({ $0.low >= 0 }) == true else { continue }
                if type.low < 0 { floors.insert(usr) }
                if let start { starts[usr] = start }
                lows.append((member.name, usr))
            }
            guard node.kind == "struct_decl" else { return }
            for (_, member) in single {
                guard let usr = member.texts["usr"], Self.sealed(member), !Self.custom(member), !given.contains(member.name),
                    Fleet.Trap.Reading.sized(member.text("interface_type"))
                else { continue }
                for low in lows {
                    caps.append(
                        .init(
                            owner: owner,
                            name: "\(low.name) \(owner) \(member.name)",
                            low: low.usr,
                            high: usr,
                            relation: .most("self.\(low.name)", "self.\(member.name).count")
                        )
                    )
                }
            }
        }

        func numeric(_ type: Swift.String) -> Swift.Bool {
            var name = type.dropFirst(2)
            while name.hasSuffix("D") || name.hasSuffix("z") { name = name.dropLast() }
            if name.hasSuffix("Sg") { name = name.dropLast(2) }
            return Fleet.Trap.Interval.of(type: "$s\(name)D") != nil || numbers.contains("s:\(name)")
        }

        private static func initial(_ node: Fleet.Trap.Node) -> Fleet.Trap.Interval? {
            start(node).flatMap(Fleet.Trap.Reading.fixed)
        }

        private static func start(_ node: Fleet.Trap.Node) -> Fleet.Trap.Node? {
            node["pattern_entries"].flatMap { $0["processed_init"] ?? $0["original_init"] }
        }

        private mutating func keep(moment member: Fleet.Trap.Node, _ binding: Fleet.Trap.Node?) {
            guard let usr = member.texts["usr"], Self.sealed(member), !Self.custom(member),
                Fleet.Trap.Reading.isInstant(member.text("interface_type"))
            else { return }
            if let start = binding.flatMap(Self.start), !Fleet.Trap.Reading.isNow(start) { return }
            moments.insert(usr)
        }

        private mutating func values(of items: [Fleet.Trap.Node]) {
            for (binding, item) in zip([nil] + items.map(Swift.Optional.some), items)
            where item.kind == "var_decl" && item.texts["readImpl"] == "stored" {
                if item.flags.contains("let"), let usr = item.texts["usr"], let value = binding.flatMap(Self.initial) { constants[usr] = value }
                keep(moment: item, binding)
            }
        }

        mutating func close(_ trees: [Fleet.Trap.Node]) {
            var spoiled: Swift.Set<Swift.String> = []
            var steps: Swift.Set<Swift.String> = []
            var spellings: [Swift.String: Swift.String] = [:]
            func visit(_ node: Fleet.Trap.Node, _ open: Swift.Bool) {
                switch node.kind {
                case "protocol":
                    for member in node.all("members") { requirements.insert(Self.spelled(member)) }

                case "func_decl":
                    let named = ["cdecl", "silgen", "expose", "objc", "dynamic", "custom"]
                    let attached = node.all("attrs").contains { attribute in named.contains { attribute.kind.contains($0) } }
                    let labels = node.parameters.map { $0.text("apiName") }
                    if node.name == "index", ["after", "before", "offsetBy"].contains(where: labels.contains), let usr = node.texts["usr"] {
                        steps.insert(usr)
                    }
                    if let usr = node.texts["usr"], ["internal", "private", "fileprivate"].contains(node.text("access")), !open, !attached {
                        closed[usr] = Self.parameters(node)
                        spellings[usr] = Self.spelled(node)
                    }

                default: break
                }
                if let params = node["params"] { spoiled.formUnion(Fleet.Trap.Reading.usrs(params)) }
                let inner = open || node.kind == "class_decl" || node.kind.hasSuffix("_decl") && node.kind != "func_decl" && Self.custom(node)
                for child in node.all("items") + node.all("members") + node.all("accessors") { visit(child, inner) }
            }
            for tree in trees { visit(tree, false) }
            for usr in spoiled { closed[usr] = nil }
            for (usr, name) in spellings {
                let base = Swift.String(name.prefix { $0 != "(" })
                if requirements.contains(name) || Fleet.Trap.Standard.requirements.contains(base) || steps.contains(usr) { closed[usr] = nil }
            }
        }

        mutating func drop(_ broken: Swift.Set<Swift.String>) -> Swift.Bool {
            let before = floors.count + caps.count + moments.count
            floors.subtract(broken)
            moments.subtract(broken)
            caps.removeAll { broken.contains($0.name) }
            return floors.count + caps.count + moments.count < before
        }
    }
#endif
