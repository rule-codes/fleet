#if Command
    internal import Fleet

    extension Fleet.Trap.Reading {
        mutating func demand(
            _ node: Fleet.Trap.Node,
            _ name: Swift.String,
            _ usr: Swift.String,
            _ arguments: [Fleet.Trap.Node],
            _ labels: [Swift.String],
            _ receiver: Fleet.Trap.Node?,
            _ facts: inout Fleet.Trap.Facts
        ) {
            guard Fleet.Trap.Standard.demands(usr, name, labels) else { return }
            let operands = name == "negate" ? [receiver].compactMap(\.self) : Fleet.Trap.Standard.arithmetic.contains(name) ? arguments : []
            if let operand = operands.first, isFraction(operand.type) { return }
            let on = name != "init" && !node.implicit && handsOn(arguments, receiver, facts)
            let after = labels == ["after"] ? arguments.first.flatMap { key($0, facts) } : nil
            if let receiver, let end = key(receiver, facts).map({ "\($0).endIndex" }), let after, facts.isBelow(after, end) {
                if name == "formIndex" { rise(after, end, &facts) }
                return
            }
            let before = labels == ["before"] ? arguments.first.flatMap { key($0, facts) } : nil
            if let receiver, let collection = key(receiver, facts), let before, walked(before, in: collection, facts) {
                if name == "formIndex" { sink(before, "\(collection).startIndex", &facts) }
                return
            }
            if Fleet.Trap.Standard.removing.contains(name), labels == [""], let receiver, let collection = key(receiver, facts),
                let operand = arguments.first, fits(operand, in: "\(collection).count", facts)
            {
                return
            }
            if name == "subscript", let receiver, arguments.count == 1, reached(arguments[0], receiver, facts) { return }
            let shown = on ? again ? opened(arguments.filter { !(reach($0, facts)?.exact ?? Self.constant($0)) }, facts) : [] : strayed(name, arguments, receiver, facts)
            let kind: Fleet.Trap.Kind = Fleet.Trap.Standard.arithmetic.contains(name) ? .arithmetic : name == "init" ? .conversion : .index
            add(kind, node, "a generic type may not accept the value", shown: shown)
            if !found.isEmpty { found[found.count - 1].carried = on }
        }

        func fits(_ count: Fleet.Trap.Node, in room: Swift.String, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            guard let spelled = key(count, facts), interval(count, facts).map({ $0.low >= 0 }) == true else { return false }
            return facts.isAtMost(spelled, room)
        }

        func walked(_ position: Swift.String, in collection: Swift.String, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            facts.isBelow("\(collection).startIndex", position) && facts.isAtMost(position, "\(collection).endIndex")
                && !parameters.contains(position) && facts.open[position] == nil
        }

        private mutating func rise(_ name: Swift.String, _ end: Swift.String, _ facts: inout Fleet.Trap.Facts) {
            let lows = facts.beneath(name)
            facts.forget([name])
            facts.set(name, atMost: end)
            for low in lows { facts.set(low, atMost: name) }
            assigned.append((name, [end], facts.beneath(name)))
        }

        private mutating func sink(_ name: Swift.String, _ start: Swift.String, _ facts: inout Fleet.Trap.Facts) {
            let highs = facts.above(name).subtracting([name])
            facts.forget([name])
            for high in highs { facts.set(name, below: high) }
            facts.set(start, atMost: name)
            assigned.append((name, highs, [start]))
        }

        func handsOn(_ arguments: [Fleet.Trap.Node], _ receiver: Fleet.Trap.Node?, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            let written = Fleet.Trap.Facts()
            let outer = receiver.flatMap { key($0, written, plain: true) }
            func own(_ node: Fleet.Trap.Node, state: Swift.Bool) -> Swift.Bool {
                guard let key = key(node, written, plain: true) else { return false }
                let first = Swift.String(key.prefix { $0 != "." })
                guard first == "self" ? state : parameters.contains(first) else { return false }
                if !state, let outer, key.hasPrefix("\(outer).") { return false }
                return !key.contains("+") && !key.contains("-") && Swift.Int128(key) == nil && facts.untouched(key)
            }
            let given = arguments.filter { $0.kind != "default_argument_expr" && $0.kind != "type_expr" }
            return !given.isEmpty && given.allSatisfy { own($0, state: false) } && (receiver.map { $0.kind == "type_expr" || own($0, state: true) } ?? true)
        }

        private func strayed(
            _ name: Swift.String,
            _ arguments: [Fleet.Trap.Node],
            _ receiver: Fleet.Trap.Node?,
            _ facts: Fleet.Trap.Facts
        ) -> Swift.Set<Swift.String>? {
            if arguments.count == 2, Fleet.Trap.Standard.arithmetic.contains(name) {
                let fixed = Self.constant(arguments[1]) || Self.bare(arguments[1]).reference?.name == "one"
                if name.hasPrefix("/") || name.hasPrefix("%") { return fixed ? nil : open(arguments[1], facts) }
                return fixed && !name.hasPrefix("*") ? open(arguments[0], facts) : nil
            }
            if name == "init", let value = arguments.first { return Self.isFraction(value.type) ? number(value, facts) : open(value, facts) }
            guard let receiver, let place = arguments.first.map(Self.bare), place.kind == "member_ref_expr", let base = place["base"],
                let edge = place.reference?.name, key(base, facts) == key(receiver, facts), key(base, facts) != nil
            else { return arguments.lazy.compactMap { reach($0, facts) == nil ? nil : outside($0, facts) }.first }
            return edge == "startIndex" ? open(receiver, facts) : nil
        }

        func reached(_ place: Fleet.Trap.Node, _ base: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            guard let collection = key(base, facts) else { return false }
            let start = "\(collection).startIndex"
            let end = "\(collection).endIndex"
            let bare = Self.bare(place)
            if let sign = Self.callee(bare)?.reference?.name, sign == "..<" || sign == "..." {
                let bounds = Self.arguments(bare).map { key($0, facts) }
                guard let first = bounds.first.flatMap(\.self), let last = bounds.last.flatMap(\.self) else { return false }
                if bounds.count == 2 { return sign == "..<" && facts.isAtMost(start, first) && facts.isAtMost(first, last) && facts.isAtMost(last, end) }
                return (bare.kind == "postfix_unary_expr" || sign == "..<") && facts.isAtMost(start, first) && facts.isAtMost(first, end)
            }
            guard let spelled = key(bare, facts) else { return false }
            return facts.isAtMost(start, spelled) && facts.isBelow(spelled, end)
        }
    }
#endif
