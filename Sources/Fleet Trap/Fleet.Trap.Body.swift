#if Command
    internal import Path
    package import Fleet

    extension Fleet.Trap {
        struct Body {
            let usr: Swift.String
            let name: Swift.String
            let file: Path::Path
            let package: Swift.String
            let module: Swift.String
            let own: Swift.Bool
            let expanded: Swift.Bool
            let visible: Swift.Bool
            let start: Swift.Int
            let end: Swift.Int
            var found: [Found] = []
            var calls: [Found] = []
            var parameters: [Swift.String] = []
            var summary = Summary()
            var symbols: [Swift.String] = []
            var source: Source?
            var open = true
            var shared = false
            var uses: Swift.Set<Swift.String> = []
            var subjects: [Swift.String: Swift.Set<Swift.String>] = [:]
            var demands: [Swift.String: Swift.Set<Swift.String>] = [:]
            var writes: Swift.Set<Swift.String> = []
            var outside: [Swift.String: Swift.String] = [:]
            var lent: Swift.Set<Swift.String> = []
            var spelled = ""
            var holder = ""
            var taken: Swift.Set<Swift.String> = []
            var isUnsafe = false
        }
    }

    extension Fleet.Trap.Body {
        static var none: Self {
            .init(usr: "", name: "", file: "none", package: "", module: "", own: false, expanded: false, visible: false, start: 0, end: 0)
        }

        private static var valued: Swift.Set<Fleet.Trap.Kind> { [.index, .arithmetic, .conversion, .range, .unwrap, .cast] }

        mutating func note(_ index: Fleet.Trap.Index) {
            let places = Swift.Set(found.map { [$0.start, $0.end] } + calls.filter { $0.needs != [] }.map { [$0.start, $0.end] })

            func named(_ node: Fleet.Trap.Node) -> Swift.Set<Swift.String> {
                var names: Swift.Set<Swift.String> = []
                if let usr = node["decl"]?.texts["decl_usr"], index.declarations[usr] != nil { names.insert(usr) }
                for child in node.children { names.formUnion(named(child)) }
                return names
            }

            func isConstant(_ node: Fleet.Trap.Node) -> Swift.Bool {
                if let usr = node["decl"]?.texts["decl_usr"] {
                    if usr.isEmpty { return false }
                    if index.stored.contains(usr), !index.fixed.contains(usr) { return false }
                }
                return node.children.allSatisfy(isConstant)
            }

            var constants: [[Swift.Int]: Swift.Set<Swift.String>] = [:]

            func visit(_ node: Fleet.Trap.Node) {
                if node.kind == "decl_ref", let usr = node.texts["decl_usr"], !usr.isEmpty {
                    subjects[usr, default: []].insert(node.texts["self"] ?? "")
                    if index.declarations[usr] != nil {
                        uses.insert(usr)
                    } else if let name = node.texts["base_name"], name == "init" || Fleet.Trap.Standard.answered.contains(name) {
                        uses.insert(usr)
                        outside[usr] = name
                    }
                }
                if own, !(node["decl"]?.texts["decl_usr"].map { $0.isEmpty || index.declarations[$0]?.own ?? false } ?? true) {
                    lent.formUnion([node.type, node["base"]?.type ?? ""])
                }
                if own, let given = node["parsed_sequence"] ?? (node.kind == "erasure_expr" ? node["sub_expr"] : nil) { lent.insert(given.type) }
                if node.kind == "keypath_expr" { writes.formUnion(named(node)) }
                if node.kind == "assign_expr", let target = node["dest"] { writes.formUnion(named(target)) }
                if node.kind == "inout_expr", let target = node["sub_expr"] { writes.formUnion(named(target)) }
                let isPlace = node.start.flatMap { start in node.end.map { places.contains([start, $0]) } } ?? false
                if isPlace, let start = node.start, let end = node.end, isConstant(node) { constants[[start, end], default: []].formUnion(named(node)) }
                node.children.forEach(visit)
            }

            if let source { ([source.tree] + source.parameters).forEach(visit) }
            for place in found.indices where Self.valued.contains(found[place].kind) { found[place].constant = constants[[found[place].start, found[place].end]] }
            for place in calls.indices { calls[place].constant = constants[[calls[place].start, calls[place].end]] }
        }
    }
#endif
