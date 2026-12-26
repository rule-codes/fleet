#if Command
    internal import Path
    package import Rule

    extension Rule.Trap {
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
            var uses: Swift.Set<Swift.String> = []
            var writes: Swift.Set<Swift.String> = []
            var asks: Swift.Set<Swift.String> = []
            var tests = false
        }
    }

    extension Rule.Trap.Body {
        private static var valued: Swift.Set<Rule.Trap.Kind> { [.index, .arithmetic, .conversion, .range, .unwrap, .cast] }

        mutating func note(_ index: Rule.Trap.Index) {
            guard let tree = source?.tree else { return }
            let places = Swift.Set(found.map { [$0.start, $0.end] } + calls.filter { $0.needs != [] }.map { [$0.start, $0.end] })
            let called = Swift.Set(calls.flatMap(\.callees))

            func named(_ node: Rule.Trap.Node) -> Swift.Set<Swift.String> {
                var names: Swift.Set<Swift.String> = []
                if let usr = node["decl"]?.texts["decl_usr"], index.declarations[usr] != nil { names.insert(usr) }
                for child in node.children { names.formUnion(named(child)) }
                return names
            }

            func isConstant(_ node: Rule.Trap.Node) -> Swift.Bool {
                if let usr = node["decl"]?.texts["decl_usr"] {
                    if usr.isEmpty { return false }
                    if index.stored.contains(usr), !index.fixed.contains(usr) { return false }
                }
                return node.children.allSatisfy(isConstant)
            }

            var constants: [[Swift.Int]: Swift.Set<Swift.String>] = [:]

            func visit(_ node: Rule.Trap.Node, _ asked: Swift.Bool) {
                if let usr = node["decl"]?.texts["decl_usr"], index.declarations[usr] != nil {
                    uses.insert(usr)
                    if asked { asks.insert(usr) }
                }
                if ["conditions", "cond", "cond_expr", "subject_expr"].contains(where: { node[$0] != nil }) { tests = true }
                if node.kind == "assign_expr", let target = node["dest"] { writes.formUnion(named(target)) }
                if node.kind == "inout_expr", let target = node["sub_expr"] { writes.formUnion(named(target)) }
                let isPlace = node.start.flatMap { start in node.end.map { places.contains([start, $0]) } } ?? false
                if isPlace, let start = node.start, let end = node.end, isConstant(node) { constants[[start, end], default: []].formUnion(named(node)) }
                for part in node.parts {
                    let isAsked =
                        asked || isPlace || ["conditions", "cond", "cond_expr", "subject_expr", "args"].contains(part.key) || node.kind == "assign_expr" && part.key == "src"
                        || node.kind == "pattern_entry" && part.key == "processed_init"
                    visit(part.node, isAsked)
                }
            }

            tests = !found.isEmpty
            visit(tree, usr.isEmpty)
            if !usr.isEmpty { asks.subtract(called.filter { callee in calls.contains { $0.needs != [] && $0.callees.contains(callee) } }) }
            for place in found.indices where Self.valued.contains(found[place].kind) { found[place].constant = constants[[found[place].start, found[place].end]] }
            for place in calls.indices { calls[place].constant = constants[[calls[place].start, calls[place].end]] }
        }
    }
#endif
