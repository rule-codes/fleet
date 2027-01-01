#if Command
    import Path
    import Fleet
    import Fleet_Reason

    extension Fleet.Trap.Listing {
        struct Gathering {
            var index = Fleet.Trap.Index()
            var bodies = Fleet.Trap.Table<Fleet.Trap.Body>(absent: .none)
            var owners: [Swift.String: [Swift.Int]] = [:]
            var broken: Swift.Set<Swift.String> = []
            var referred: Swift.Set<Swift.String> = []
            var imports: [Swift.String: Swift.Set<Swift.String>] = [:]
            var cleared: [Swift.Int: Swift.Set<Fleet.Trap.Spot>] = [:]
            var properties: [Swift.String: Fleet.Trap.Property] = [:]
            var filled: [Swift.String: Swift.Set<Swift.String>] = [:]
            var shapes = Fleet.Trap.Table<Fleet.Trap.Shape>(absent: .none)
            var enclosing: [Swift.String: Swift.Int] = [:]
            var outside: [Swift.String: Swift.String] = [:]
            var positions: [Swift.String: Swift.Set<Swift.String>] = [:]
        }
    }

    extension Fleet.Trap.Listing.Gathering {
        mutating func gather(_ module: Fleet.Trap.Module) {
            let trees = module.files.map(\.tree)
            index.shims.formUnion(module.shims)
            imports[module.name, default: []].formUnion(
                trees.flatMap { $0.all("items") }.filter { $0.kind == "import_decl" }.compactMap { $0.texts["module_path"] }
            )
            for file in module.files { shape(file.tree.all("items"), file: .init(package: module.package, path: file.path), module: module) }
            index.count(trees)
            index.release(trees)
            for _ in 0..<2 {
                for tree in trees { index.add(tree, module: module.name, own: module.own) }
            }
            index.suppose(trees)
            index.close(trees)
            let before = (bodies: bodies.count, owners: owners)
            func again(_ gathering: inout Self) {
                gathering.bodies.keep(first: before.bodies)
                gathering.owners = before.owners
                gathering.broken = []
                for file in module.files { gathering.gather(file.tree.all("items"), file: file.path, module: module) }
            }
            again(&self)
            while index.drop(broken) { again(&self) }
            for _ in 0..<3 {
                let changed = learn(from: before.bodies)
                if !changed { break }
                again(&self)
            }
            let traps = trapping(passed: false)
            for number in bodies.numbers where number >= before.bodies {
                bodies[number].note(index)
                outside.merge(bodies[number].outside) { $1 }
                if !traps[number] { bodies[number].source = nil }
            }
            index.caps = []
            index.entries = [:]
            index.closed = [:]
            referred = []
        }

        private mutating func learn(from first: Swift.Int) -> Swift.Bool {
            var changed = false
            var entries: [Swift.String: Fleet.Trap.Entry] = [:]
            var barred = referred
            for number in bodies.numbers where number >= first {
                let body = bodies[number]
                for symbol in body.symbols {
                    let open = index.declarations[symbol]?.overridable ?? false
                    let summary = open ? Fleet.Trap.Summary(parameters: body.summary.parameters, needs: body.summary.needs) : body.summary
                    guard index.summaries[symbol] != summary else { continue }
                    index.summaries[symbol] = summary
                    changed = true
                }
                for call in body.calls {
                    for usr in call.callees where index.closed[usr] != nil {
                        guard let entry = call.entry else {
                            barred.insert(usr)
                            continue
                        }
                        entries[usr] = entries[usr].map { $0.met(entry) } ?? entry
                    }
                }
            }
            for usr in barred { entries[usr] = nil }
            if entries != index.entries {
                index.entries = entries
                changed = true
            }
            return changed
        }
    }

    extension Fleet.Trap.Listing.Gathering {
        mutating func gather(
            _ nodes: [Fleet.Trap.Node],
            file: Path::Path,
            module: Fleet.Trap.Module,
            aliases: [Swift.String] = [],
            given: [Swift.String] = [],
            settable: Swift.Bool = false,
            held: Swift.String = "",
            open: Swift.Bool = true,
            holder: Swift.String = "",
            outer: Fleet.Trap.Node? = nil
        ) {
            for node in nodes where !node.unavailable {
                switch node.kind {
                case "struct_decl", "enum_decl", "extension_decl", "class_decl", "protocol":
                    let members = node.all("members")
                    fill(members)
                    let usr = node.texts["extended_type"].map { "s:\(Fleet.Trap.Index.nominal($0))" } ?? node.text("usr")
                    gather(members, file: file, module: module, open: open && !index.hides(node), holder: usr)

                case "var_decl", "subscript_decl":
                    if node.name == "startIndex" { positions[holder, default: []].insert(node.text("interface_type")) }
                    if node.kind == "var_decl", let usr = node.texts["usr"], let start = node.start, !node.expanded {
                        properties[usr] = .init(
                            file: .init(package: module.package, path: file),
                            module: module.name,
                            start: start,
                            wrappers: node.all("attrs").filter { $0.kind == "custom_attr" && $0.type.hasPrefix("$s") }.map { "s:\(Fleet.Trap.Index.nominal($0.type))" },
                            shared: Self.shared(node) || node.all("accessors").contains { $0.flags.contains("set") && Self.shared($0) }
                        )
                    }
                    gather(
                        node.all("accessors"),
                        file: file,
                        module: module,
                        aliases: [node.texts["usr"]].compactMap(\.self),
                        given: Self.parameters(node),
                        settable: node.all("accessors").contains { $0.flags.contains("set") && Self.visible($0) },
                        held: node.name,
                        open: open,
                        holder: holder,
                        outer: node
                    )

                case "func_decl", "constructor_decl", "destructor_decl", "accessor_decl":
                    guard !node.implicit, let body = node["body"] else { continue }
                    read(
                        body,
                        of: node,
                        file: file,
                        module: module,
                        symbols: [node.texts["usr"]].compactMap(\.self) + aliases,
                        given: given,
                        settable: settable,
                        held: held,
                        open: open,
                        holder: holder,
                        outer: outer
                    )

                case "pattern_binding_decl":
                    guard !node.implicit else { continue }
                    read(node, of: node, file: file, module: module, symbols: [])

                case "top_level_code_decl":
                    if let body = node["body"] { read(body, of: node, file: file, module: module, symbols: []) }

                default:
                    continue
                }
            }
        }

        private mutating func shape(_ nodes: [Fleet.Trap.Node], file: Fleet.Trap.File, module: Fleet.Trap.Module) {
            for node in nodes where !node.implicit {
                let extended = node.texts["extended_type"].map { "s:\(Fleet.Trap.Index.nominal($0))" }
                guard ["struct_decl", "enum_decl", "class_decl", "protocol", "typealias", "extension_decl"].contains(node.kind),
                    let start = node.start, let usr = extended ?? node.texts["usr"]
                else { continue }
                let members = node.all("members")
                let usrs = members.compactMap { $0.texts["usr"] }
                if extended == nil { for member in usrs { enclosing[member] = shapes.count } }
                shapes.append(
                    .init(
                        name: node.name,
                        usr: usr,
                        file: file,
                        module: module.name,
                        own: module.own,
                        start: node.expanded ? -1 : start,
                        extends: extended != nil,
                        conforms: node.conforms,
                        refines: node.refines,
                        members: usrs
                    )
                )
                shape(members, file: file, module: module)
            }
        }

        func answers(to usr: Swift.String) -> [Swift.String] {
            if let name = outside[usr] { return index.members(named: name, answering: usr) }
            var answers = index.declarations[usr]?.requirement == true ? index.members(witnessing: usr) : []
            var waiting = answers + [usr]
            while let next = waiting.popLast() {
                let over = Fleet.Trap.every(next, of: index.overriding).filter { !answers.contains($0) }
                answers += over
                waiting += over
            }
            return answers
        }

        private mutating func fill(_ members: [Fleet.Trap.Node]) {
            let stored = members.filter { $0.kind == "var_decl" && $0.texts["readImpl"] == "stored" && !$0.flags.contains("static") }.compactMap { $0.texts["usr"] }
            for member in members where member.kind == "constructor_decl" && member.implicit {
                if let usr = member.texts["usr"] { filled[usr] = .init(stored) }
            }
        }

        private static func visible(_ node: Fleet.Trap.Node) -> Swift.Bool {
            ["public", "open"].contains(node.text("access"))
        }

        private static func shared(_ node: Fleet.Trap.Node) -> Swift.Bool {
            node.texts["access"] == "package"
        }

        private static func entered(_ node: Fleet.Trap.Node, settable: Swift.Bool) -> Swift.Bool {
            switch node.kind {
            case "func_decl", "constructor_decl": visible(node)
            case "accessor_decl": node.flags.isDisjoint(with: ["willSet", "didSet"]) ? visible(node) : settable
            default: true
            }
        }

        private static func parameters(_ node: Fleet.Trap.Node) -> [Swift.String] {
            node.parameters.map(\.name)
        }

        private mutating func read(
            _ body: Fleet.Trap.Node,
            of node: Fleet.Trap.Node,
            file: Path::Path,
            module: Fleet.Trap.Module,
            symbols: [Swift.String],
            given: [Swift.String] = [],
            settable: Swift.Bool = false,
            held: Swift.String = "",
            open: Swift.Bool = true,
            holder: Swift.String = "",
            outer: Fleet.Trap.Node? = nil
        ) {
            var reading = Fleet.Trap.Reading(index: index, parameters: .init(Self.parameters(node) + given))
            reading.making = node.kind == "constructor_decl"
            reading.hidden = node.kind == "destructor_decl" || Fleet.Trap.Index.closed(node)
            reading.capturing = module.own
            let fractions = index.fractions(in: node.demands)
            reading.fractions.formUnion(fractions)
            reading.read(body, usr: symbols.first ?? "")
            broken.formUnion(reading.broken)
            referred.formUnion(reading.referred)
            let found = reading.found
            let calls = reading.calls
            var made = Fleet.Trap.Body(
                usr: symbols.first ?? "",
                name: held.isEmpty ? node.name : held,
                file: file,
                package: module.package,
                module: module.name,
                own: module.own,
                expanded: node.expanded,
                visible: Self.entered(node, settable: settable),
                start: node.start ?? 0,
                end: node.end ?? 0
            )
            made.found = found
            made.calls = calls
            made.parameters = Self.parameters(node) + given
            made.open = open && made.visible
            made.shared = Self.shared(node)
            made.holder = holder
            made.taken = .init(node.parameters.map { $0.text("interface_type") })
            made.spelled = Fleet.Trap.Index.spelled(outer ?? node)
            made.isUnsafe = ([node] + [outer].compactMap(\.self)).contains { $0.all("attrs").contains { $0.kind == "unsafe_attr" } }
            made.demands = node.demands
            let owner = reading.making ? nil : index.owner(of: made.usr)
            made.source = .init(
                tree: body,
                parameters: node.parameters,
                making: reading.making,
                hidden: reading.hidden,
                state: .init(index.caps.filter { $0.owner == owner }.map(\.relation)),
                own: Fleet.Trap.Source.own(body),
                fractions: fractions
            )
            made.summary = .of(reading.outcomes, parameters: made.parameters, needs: Self.needs(reading))
            made.symbols = Self.symbols(node, symbols)
            for symbol in symbols { owners[symbol, default: []].append(bodies.count) }
            bodies.append(made)
        }

        private static func symbols(_ node: Fleet.Trap.Node, _ symbols: [Swift.String]) -> [Swift.String] {
            guard node.kind == "accessor_decl" else { return symbols }
            return symbols.dropFirst().map { node.flags.contains("get") ? $0 : "set \($0)" }
        }

        private static func needs(_ reading: Fleet.Trap.Reading) -> Swift.Set<Fleet.Trap.Relation>? {
            var needs: Swift.Set<Fleet.Trap.Relation> = []
            for asked in reading.found.filter({ $0.kind != .unseen || $0.filled }).map(\.needs) + reading.calls.map(\.needs) {
                guard let asked else { return nil }
                needs.formUnion(asked)
            }
            return needs.count > 16 ? nil : needs
        }

        func carrying(_ trapping: Fleet.Trap.Table<Swift.Bool>) -> Fleet.Trap.Table<Swift.Bool> {
            let start = bodies.map { body in
                body.found.contains(where: \.carried)
                    || body.calls.contains { call in call.vague && call.handed && call.callees.contains { Fleet.Trap.every($0, of: owners).contains { trapping[$0] } } }
            }
            return spread(from: start) { _, call, _ in call.handed ? .follows : .none }
        }

        func trapping(
            passed: Swift.Bool,
            carrying: Fleet.Trap.Table<Swift.Bool>? = nil,
            near: [Swift.String: Swift.Set<Swift.String>]? = nil
        ) -> Fleet.Trap.Table<Swift.Bool> {
            let start = bodies.map { body in body.found.contains { (carrying == nil || !$0.carried) && ($0.kind != .unseen || $0.filled) && ($0.passed || !passed) } }
            return spread(from: start) { number, call, callee in
                guard call.needs != [], call.passed || !passed, near.map({ Fleet.Trap.every(bodies[number].module, of: $0).contains(bodies[callee].module) }) ?? true else { return .none }
                return !call.handed && carrying?[callee] ?? false ? .holds : .follows
            }
        }

        private enum Link {
            case none
            case follows
            case holds
        }

        private func spread(from start: [Swift.Bool], _ link: (Swift.Int, Fleet.Trap.Found, Swift.Int) -> Link) -> Fleet.Trap.Table<Swift.Bool> {
            let start = Fleet.Trap.Table(start, absent: false)
            var marked = start
            var callers: [Swift.Int: [Swift.Int]] = [:]
            for number in bodies.numbers where !start[number] {
                for call in bodies[number].calls {
                    for callee in call.callees.flatMap({ Fleet.Trap.every($0, of: owners) }) {
                        switch link(number, call, callee) {
                        case .none: continue
                        case .follows: callers[callee, default: []].append(number)
                        case .holds: marked[number] = true
                        }
                    }
                }
            }
            var waiting = marked.numbers.filter { marked[$0] }
            while let next = waiting.popLast() {
                for caller in Fleet.Trap.every(next, of: callers) where !marked[caller] {
                    marked[caller] = true
                    waiting.append(caller)
                }
            }
            return marked
        }

        func shown() -> Fleet.Trap.Table<[Swift.Set<Swift.String>]> {
            var shown = Fleet.Trap.Table(bodies.map { body in body.found.filter { $0.kind != .unseen }.compactMap(\.shown) }, absent: [])
            var changed = true
            while changed {
                changed = false
                for (number, body) in bodies.enumerated() {
                    for call in body.calls {
                        for roots in reached(call, shown) where shown[number].count < 8 && !shown[number].contains(roots) {
                            shown[number].append(roots)
                            changed = true
                        }
                    }
                }
            }
            return shown
        }

        func reached(_ call: Fleet.Trap.Found, _ shown: Fleet.Trap.Table<[Swift.Set<Swift.String>]>) -> [Swift.Set<Swift.String>] {
            guard call.shown != nil, call.needs != [] else { return [] }
            return call.callees.flatMap { Fleet.Trap.every($0, of: owners) }.flatMap { callee in
                shown[callee].compactMap { mapped($0, call, bodies[callee].parameters) }
            }
        }

        func reached(
            _ call: Fleet.Trap.Found,
            in number: Swift.Int,
            near: [Swift.String: Swift.Set<Swift.String>],
            _ holds: (Swift.Int) -> Swift.Bool
        ) -> [Swift.Int] {
            guard call.needs != [] else { return [] }
            let reach = Fleet.Trap.every(bodies[number].module, of: near)
            return call.callees.flatMap { Fleet.Trap.every($0, of: owners) }.filter { holds($0) && reach.contains(bodies[$0].module) }
        }

        func mapped(
            _ roots: Swift.Set<Swift.String>,
            _ call: Fleet.Trap.Found,
            _ parameters: [Swift.String]
        ) -> Swift.Set<Swift.String>? {
            var result: Swift.Set<Swift.String> = []
            for root in roots {
                let first = Swift.String(root.prefix { $0 != "." })
                let rest = root.dropFirst(first.count)
                if first == "self" {
                    guard let receiver = call.receiver else { return nil }
                    let key = "\(receiver)\(rest)"
                    guard !call.tested.contains(where: { $0 == key || $0.hasPrefix("\(key).") || key.hasPrefix("\($0).") }) else { return nil }
                    result.insert(key)
                } else {
                    guard let place = parameters.firstIndex(of: first), place < call.given.count, let given = call.given[place] else { return nil }
                    if given.count == 1, let one = given.first { result.insert("\(one)\(rest)") } else { result.formUnion(given) }
                }
            }
            return result
        }

        func callers() -> [Swift.Int: [(body: Swift.Int, call: Fleet.Trap.Found)]] {
            var callers: [Swift.Int: [(body: Swift.Int, call: Fleet.Trap.Found)]] = [:]
            for (number, body) in bodies.enumerated() {
                for call in body.calls where call.shown != nil {
                    for callee in call.callees.flatMap({ Fleet.Trap.every($0, of: owners) }) { callers[callee, default: []].append((number, call)) }
                }
            }
            return callers
        }

        func entered(
            _ roots: Swift.Set<Swift.String>,
            _ number: Swift.Int,
            _ callers: [Swift.Int: [(body: Swift.Int, call: Fleet.Trap.Found)]]
        ) -> Swift.Bool {
            var seen: [Swift.Int: Swift.Set<Swift.Set<Swift.String>>] = [:]
            var waiting = [(body: number, roots: roots)]
            while let next = waiting.popLast() {
                if next.roots.isEmpty || bodies[next.body].visible { return true }
                guard seen[next.body, default: []].insert(next.roots).inserted else { continue }
                for caller in Fleet.Trap.every(next.body, of: callers) {
                    if let given = mapped(next.roots, caller.call, bodies[next.body].parameters) { waiting.append((caller.body, given)) }
                }
            }
            return false
        }
    }

    extension Fleet.Trap.Listing.Gathering {
        func near() -> [Swift.String: Swift.Set<Swift.String>] {
            imports.keys.reduce(into: [:]) { near, module in
                var seen: Swift.Set<Swift.String> = []
                var waiting = [module]
                while let next = waiting.popLast() {
                    if seen.insert(next).inserted { waiting += Fleet.Trap.every(next, of: imports) }
                }
                near[module] = seen
            }
        }

        func named() -> Self {
            var gathering = self
            for number in bodies.numbers { gathering.bodies[number].calls.removeAll(where: \.vague) }
            return gathering
        }

        func without(_ sites: [Swift.Int: Swift.Set<Fleet.Trap.Spot>]) -> Self {
            var gathering = self
            for (number, spots) in sites {
                gathering.cleared[number, default: []].formUnion(spots)
                gathering.bodies[number].found.removeAll { spots.contains($0.spot) }
                gathering.bodies[number].calls.removeAll { spots.contains($0.spot) }
            }
            return gathering
        }

        func causes(_ callees: [Swift.Int], _ traps: Fleet.Trap.Table<Swift.Bool>) -> [Fleet.Trap.Site] {
            var causes: [Fleet.Trap.Site] = []
            var seen: Swift.Set<Swift.Int> = []
            var level = callees
            while !level.isEmpty, causes.count < Fleet.Trap.Listing.most {
                var next: [Swift.Int] = []
                for number in level where traps[number] && seen.insert(number).inserted {
                    causes += bodies[number].found.filter(\.traps).map { .init(body: number, spot: $0.spot) }
                    for call in bodies[number].calls where call.needs != [] {
                        next += call.callees.flatMap { Fleet.Trap.every($0, of: owners) }
                    }
                }
                level = next
            }
            return .init(causes.prefix(Fleet.Trap.Listing.most))
        }

        func cause(_ site: Fleet.Trap.Site, _ record: Fleet.Trap.Listing.Record) -> Fleet.Trap.Cause? {
            let body = bodies[site.body]
            guard let found = (body.found + body.calls).first(where: { $0.spot == site.spot }),
                let text = record.texts[.init(package: body.package, path: body.file)]
            else { return nil }
            let position = text.position(body.expanded ? 0 : found.expanded ? body.start : found.start)
            return .init(
                package: body.package,
                file: body.file,
                line: position.line,
                column: position.column,
                place: record.place(found, in: site.body)
            )
        }
    }
#endif
