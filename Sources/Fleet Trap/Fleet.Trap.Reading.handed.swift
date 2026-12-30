#if Command
    internal import Fleet

    extension Fleet.Trap.Reading {
        func isFraction(_ type: Swift.String) -> Swift.Bool {
            Self.isFraction(type) || type.hasPrefix("$s") && fractions.contains(Fleet.Trap.Handed.unmarked(type))
        }

        func named(_ node: Fleet.Trap.Node) -> Fleet.Trap.Node? { Self.callee(node)?["decl"] ?? node["decl"] }

        func values(
            _ usr: Swift.String,
            _ named: Fleet.Trap.Node?,
            _ arguments: [Fleet.Trap.Node],
            _ receiver: Fleet.Trap.Node?,
            _ facts: Fleet.Trap.Facts
        ) -> Fleet.Trap.Handed? {
            guard let names = index.declarations[usr]?.parameters, names.count == arguments.count else { return nil }
            var handed = Fleet.Trap.Handed(entry: entry(names, arguments, receiver, facts))
            handed.left = .init(zip(names, arguments).filter { $0.1.kind == "default_argument_expr" }.map(\.0))
            var apart: Swift.Set<Swift.String> = []
            for (type, argument) in zip(index.taken[usr] ?? [], arguments) where Self.generic(type) {
                let name = Fleet.Trap.Handed.unmarked(type)
                let given = Fleet.Trap.Handed.unmarked(argument.type)
                if given.isEmpty || handed.types[name].map({ $0 != given }) == true { apart.insert(name) }
                handed.types[name] = given
            }
            for name in apart { handed.types[name] = nil }
            if let named, named.texts["decl_usr"] == usr {
                for (name, type) in named.stands where isFraction(type) {
                    handed.types[name] = Self.isFraction(type) ? Fleet.Trap.Handed.unmarked(type) : Fleet.Trap.Handed.fraction
                }
            }
            handed.receiver = receiver.flatMap { $0.kind == "type_expr" ? nil : Fleet.Trap.Handed.unmarked($0.type) }
            return handed
        }

        mutating func take(_ handed: Fleet.Trap.Handed, defaults: [Fleet.Trap.Node], _ facts: inout Fleet.Trap.Facts) {
            var ranges = handed.entry.ranges
            for parameter in defaults where handed.left.contains(parameter.name) {
                facts.open[parameter.name] = nil
                guard let standing = parameter["expression"] else { continue }
                var apart = self
                var none = Fleet.Trap.Facts()
                ranges[parameter.name] = apart.values(standing, &none)
            }
            for (name, range) in ranges {
                facts.take(.from(name, range.low))
                facts.take(.upTo(name, range.high))
                guard range.low == range.high, !changing.contains(name) else { continue }
                facts.open[name] = nil
                facts.reaches[name] = .init(low: range.low, high: range.high, roots: [])
            }
            for relation in handed.entry.relations { facts.take(relation) }
        }

        func freed(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Set<Swift.String>? {
            guard let (summary, _) = summary(of: node, facts), let free = summary.free else { return nil }
            var roots: Swift.Set<Swift.String> = []
            for root in free {
                let first = Swift.String(root.prefix { $0 != "." })
                guard let given = argument(of: Self.bare(node), named: first, summary), let open = open(given, facts), open.count == 1, let one = open.first,
                    roots.insert("\(one)\(root.dropFirst(first.count))").inserted
                else { return nil }
            }
            return roots
        }
    }
#endif
