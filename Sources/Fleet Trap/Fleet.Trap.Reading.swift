#if Command
    package import Fleet

    extension Fleet.Trap {
        struct Reading {
            let index: Index
            var found: [Found] = []
            var calls: [Found] = []
            var changing: Swift.Set<Swift.String> = []
            var unowned: Swift.Set<Swift.String> = []
            var parameters: Swift.Set<Swift.String> = []
            var fractions: Swift.Set<Swift.String> = [Fleet.Trap.Handed.fraction]
            var once = false
            var caught = false
            var making = false
            var hidden = false
            var capturing = false
            var spanned: Swift.Set<Swift.String> = []
            var again = false
            var lent: [Swift.String: Lent] = [:]
            var loose: Swift.Set<Swift.String> = []
            var writes: [Swift.String: Swift.Int] = [:]
            var depth = 0
            var writable: Swift.String?
            var nested = 0
            var yields = false
            var deferred: Swift.Set<Swift.String> = []
            var storing = false
            var stored: Fleet.Trap.Node?
            var outcomes: [Outcome] = []
            var broken: Swift.Set<Swift.String> = []
            var capped: [Index.Cap] = []
            var referred: Swift.Set<Swift.String> = []
            var summed: [(name: Swift.String, number: Fleet.Trap.Fraction)] = []
            var captured: Swift.Set<Swift.String> = []
            var assigned: [(name: Swift.String, atMost: Swift.Set<Swift.String>, atLeast: Swift.Set<Swift.String>)] = []

            init(index: Index, parameters: Swift.Set<Swift.String> = []) {
                self.index = index
                self.parameters = parameters
            }
        }
    }

    extension Fleet.Trap.Reading {
        mutating func read(_ body: Fleet.Trap.Node, usr: Swift.String = "", facts: Fleet.Trap.Facts = .init(), handed: Fleet.Trap.Handed? = nil, defaults: [Fleet.Trap.Node] = []) {
            var facts = facts
            changing = changed(body, plain: true)
            writes = written(body)
            for name in parameters { facts.open[name] = name }
            loose = Self.loosened(body, by: parameters)
            if let handed { take(handed, defaults: defaults, &facts) }
            if let entry = index.entries[usr] {
                for (name, range) in entry.ranges { facts.ranges[name] = range }
                for relation in entry.relations { facts.take(relation) }
            }
            if !making, let owner = index.owner(of: usr) {
                for cap in index.caps where cap.owner == owner { facts.take(cap.relation) }
            }
            deferred = Self.deferred(body).reduce(into: []) { $0.formUnion(changed($1)) }
            captured = Self.nested(body).reduce(into: []) { $0.formUnion(changed($1)) }
            prepare(body, usr: usr, &facts)
            _ = value(body, &facts)
            if !leaves(body) { check(facts) }
        }

        private static func deferred(_ node: Fleet.Trap.Node) -> [Fleet.Trap.Node] {
            node.kind == "defer_stmt" ? [node] : node.children.flatMap(deferred)
        }

        private static func nested(_ node: Fleet.Trap.Node) -> [Fleet.Trap.Node] {
            ["closure_expr", "func_decl", "defer_stmt"].contains(node.kind) ? [node] : node.children.flatMap(nested)
        }

        func passes(_ node: Fleet.Trap.Node) -> Swift.Bool {
            let bare = Self.bare(node)
            if bare.kind == "declref_expr", let named = bare.reference, named.usr.isEmpty, parameters.contains(named.name), !changing.contains(named.name) {
                return true
            }
            if bare.kind == "closure_expr" { return false }
            return bare.children.contains { passes($0) }
        }

        mutating func add(
            _ kind: Fleet.Trap.Kind,
            _ node: Fleet.Trap.Node,
            _ reason: Swift.String,
            stated: Swift.Bool = false,
            shown: Swift.Set<Swift.String>? = nil,
            needs: Swift.Set<Fleet.Trap.Relation>? = nil
        ) {
            guard let start = node.start, let end = node.end else { return }
            let isGiven = passes(node)
            var place = Fleet.Trap.Found(kind: kind, start: start, end: end, reason: reason, passed: stated || isGiven, stated: stated, isGiven: isGiven)
            place.shown = caught ? nil : shown
            place.needs = needs
            place.expanded = node.expanded
            found.append(place)
        }

        func written(_ node: Fleet.Trap.Node) -> [Swift.String: Swift.Int] {
            var names: [Swift.String] = []
            func visit(_ node: Fleet.Trap.Node) {
                if node.kind == "assign_expr" || node.kind == "inout_expr", let target = node["dest"] ?? node["sub_expr"],
                    let name = key(target, .init(), plain: true)
                {
                    names.append(name)
                }
                for child in node.children { visit(child) }
            }
            visit(node)
            return Swift.Dictionary(grouping: names, by: \.self).mapValues(\.count)
        }

        func sole(_ node: Fleet.Trap.Node) -> Swift.String? {
            guard depth == 0, let name = key(node, .init(), plain: true), writes[name] == 1 else { return nil }
            return name
        }

        static func bare(_ node: Fleet.Trap.Node) -> Fleet.Trap.Node {
            switch node.kind {
            case "load_expr", "paren_expr", "inject_into_optional", "inout_expr", "erasure_expr", "coerce_expr", "implicit_conversion_expr",
                "open_existential_expr", "function_conversion_expr", "derived_to_base_expr", "conditional_bridge_from_objc_expr",
                "underlying_to_opaque_expr", "consume_expr", "borrow_expr", "unsafe_expr", "copy_expr":
                guard let inner = node.kind == "open_existential_expr" ? node.all("sub_expr").last : node["sub_expr"] else { return node }
                return bare(inner)

            default:
                return node
            }
        }

        func key(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts, plain: Swift.Bool = false) -> Swift.String? {
            let node = Self.bare(node)
            switch node.kind {
            case "declref_expr":
                guard let name = node.reference?.name else { return nil }
                return facts.resolved(name)

            case "member_ref_expr":
                guard let base = node["base"], let (name, usr) = node.reference, let prefix = key(base, facts, plain: plain) else { return nil }
                if plain { return facts.resolved("\(prefix).\(name)") }
                if index.sole.contains(usr), index.numeric(node.type) { return prefix }
                if counts(node, facts), let known = summary(of: node, facts), let result = known.summary.key.flatMap({ Fleet.Trap.Summary.renamed($0, known.name) }) {
                    return facts.resolved(result)
                }
                let computed = index.declarations[usr] != nil && !index.stored.contains(usr)
                return facts.resolved("\(prefix).\(name)\(computed ? "()" : "")")

            case "call_expr":
                guard !plain else { return nil }
                if let argument = Self.converted(node) { return key(argument, facts) }
                guard counts(node, facts) else { return nil }
                return summary(of: node, facts).flatMap { found in found.summary.key.flatMap { Fleet.Trap.Summary.renamed($0, found.name) } }
                    .map(facts.resolved)

            case "type_value_expr":
                return plain ? nil : node.texts["param_type"].map { "#\(Fleet.Trap.Handed.unmarked($0)).count" }

            case "tuple_element_expr":
                return node["base"].flatMap { key($0, facts, plain: plain) }.flatMap { base in node.texts["field #"].map { facts.resolved("\(base).\($0)") } }

            case "integer_literal_expr":
                return Self.literal(node).map { "\($0.low)" }

            case "binary_expr":
                let arguments = Self.arguments(node)
                guard let sign = Self.callee(node)?.reference?.name, sign == "+" || sign == "-", arguments.count == 2,
                    let left = key(arguments[0], facts, plain: plain), let right = key(arguments[1], facts, plain: plain)
                else { return nil }
                return "\(left)\(sign)\(right)"

            default:
                return nil
            }
        }

        static func arguments(_ node: Fleet.Trap.Node) -> [Fleet.Trap.Node] {
            (node["args"]?.all("args") ?? []).compactMap { $0["expr"] }
        }

        static func labels(_ node: Fleet.Trap.Node) -> [Swift.String] {
            (node["args"]?.all("args") ?? []).map { $0.texts["label"] ?? "" }
        }

        static func callee(_ node: Fleet.Trap.Node) -> Fleet.Trap.Node? {
            guard let function = node["fn"] else { return nil }
            let bare = Self.bare(function)
            switch bare.kind {
            case "dot_syntax_call_expr", "constructor_ref_call_expr", "dot_syntax_base_ignored":
                return callee(bare) ?? bare["rhs"].map(Self.bare)

            default:
                return bare
            }
        }

        static func receiver(_ node: Fleet.Trap.Node) -> Fleet.Trap.Node? {
            var applied = node["fn"]
            while let next = applied, arguments(next).isEmpty { applied = next["fn"] }
            return applied.flatMap { arguments($0).first }
        }

        func searched(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.String? {
            let bare = Self.bare(node)
            if bare.kind == "member_ref_expr", let view = bare.reference?.name, ["utf8", "utf16", "unicodeScalars"].contains(view),
                let base = bare["base"]
            {
                return searched(base, facts)
            }
            if bare.kind == "subscript_expr", let base = bare["base"], let range = Self.arguments(bare).first,
                let sign = Self.callee(Self.bare(range))?.reference?.name, sign == "..." || sign == "..<"
            {
                return searched(base, facts)
            }
            return key(bare, facts)
        }

        func bounds(of node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> (below: Swift.Set<Swift.String>, atMost: Swift.Set<Swift.String>) {
            let bare = Self.bare(node)
            if bare.kind == "declref_expr" || bare.kind == "member_ref_expr", let spelled = key(bare, facts) {
                var most = facts.atMost[spelled] ?? []
                most.insert(spelled)
                for bound in most where bound.hasSuffix(".startIndex") { most.insert("\(bound.dropLast(".startIndex".count)).endIndex") }
                return (facts.below[spelled] ?? [], most)
            }
            if Self.callee(bare)?.reference?.name == "index", Self.labels(bare) == ["after"], let inner = Self.arguments(bare).first,
                let spelled = key(inner, facts), let collection = Self.receiver(bare).flatMap({ searched($0, facts) }),
                facts.isBelow(spelled, "\(collection).endIndex")
            {
                return ([], ["\(collection).endIndex"])
            }
            if let (_, inner) = preceding(bare, facts) { return (facts.above(inner), []) }
            return lesser(bare, facts) ?? ([], [])
        }

        private func lesser(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> (below: Swift.Set<Swift.String>, atMost: Swift.Set<Swift.String>)? {
            guard let choice = Self.choice(node), choice.name == "min", Fleet.Trap.Interval.of(type: node.type) != nil else { return nil }
            return [choice.first, choice.last].reduce(into: ([], [])) { whole, part in
                let one = bounds(of: part, facts)
                whole.below.formUnion(one.below)
                whole.atMost.formUnion(one.atMost)
                if let key = key(part, facts), Swift.Int128(key) == nil { whole.atMost.insert(key) }
            }
        }

        func greater(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Set<Swift.String> {
            let bare = Self.bare(node)
            guard let choice = Self.choice(bare), choice.name == "max", Fleet.Trap.Interval.of(type: bare.type) != nil else { return [] }
            return .init([choice.first, choice.last].compactMap { key($0, facts) }.filter { Swift.Int128($0) == nil })
        }

        static func choice(_ node: Fleet.Trap.Node) -> (name: Swift.String, first: Fleet.Trap.Node, last: Fleet.Trap.Node)? {
            let arguments = arguments(node)
            guard let callee = callee(node)?.reference, callee.usr.hasPrefix("s:s3miny") || callee.usr.hasPrefix("s:s3maxy"), arguments.count == 2,
                let first = arguments.first, let last = arguments.last
            else { return nil }
            return (callee.name, first, last)
        }

        func preceding(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> (start: Swift.String, position: Swift.String)? {
            let bare = Self.bare(node)
            guard let callee = Self.callee(bare)?.reference, callee.name == "index", Self.labels(bare) == ["before"], Fleet.Trap.Standard.declares(callee.usr),
                let position = Self.arguments(bare).first.flatMap({ key($0, facts) }),
                let collection = Self.receiver(bare).flatMap({ searched($0, facts) }), walked(position, in: collection, facts)
            else { return nil }
            return ("\(collection).startIndex", position)
        }

        func changed(_ node: Fleet.Trap.Node, plain: Swift.Bool = false) -> Swift.Set<Swift.String> {
            var names: Swift.Set<Swift.String> = []
            func add(_ target: Fleet.Trap.Node) {
                if let name = key(target, .init(), plain: true) { names.insert(name) }
                guard !plain else { return }
                if let name = key(target, .init()) { names.insert(name) }
                let bare = Self.bare(target)
                if bare.kind == "tuple_expr" { bare.all("elements").forEach(add) }
                if bare.kind == "member_ref_expr", let usr = bare.reference?.usr, index.declarations[usr] != nil, !index.stored.contains(usr),
                    let base = bare["base"]
                {
                    add(base)
                }
            }
            func visit(_ node: Fleet.Trap.Node) {
                if node.kind == "assign_expr", let target = node["dest"] { add(target) }
                if node.kind == "inout_expr", let inner = node["sub_expr"] { add(inner) }
                if node.kind == "subscript_expr", let base = node["base"] {
                    for child in Self.bare(base).children { visit(child) }
                    for part in node.parts where part.key != "base" { visit(part.node) }
                    return
                }
                for child in node.children { visit(child) }
            }
            visit(node)
            return names
        }
    }
#endif
