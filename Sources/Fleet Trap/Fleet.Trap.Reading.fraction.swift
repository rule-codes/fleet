#if Command
    internal import Fleet

    extension Fleet.Trap.Reading {
        private typealias Width = Fleet.Trap.Fraction.Width

        func fraction(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Fleet.Trap.Fraction? {
            let bare = Self.bare(node)
            guard let width = Width(bare.type) else { return nil }
            var known = computed(bare, width, facts) ?? .any
            if let stated = key(bare, facts).flatMap({ facts.numbers[$0] }) { known = known.met(stated) }
            return known.isKnown ? known : nil
        }

        private func computed(_ bare: Fleet.Trap.Node, _ width: Width, _ facts: Fleet.Trap.Facts) -> Fleet.Trap.Fraction? {
            func all(_ node: Fleet.Trap.Node) -> Fleet.Trap.Fraction { fraction(node, facts) ?? .any }
            if bare.kind == "float_literal_expr" || bare.kind == "integer_literal_expr" {
                return bare.texts["value"].flatMap { Self.stated($0, width) }.map { bare.flags.contains("negative") ? $0.negated : $0 }
            }
            if bare.kind == "ternary_expr", let test = bare["cond_expr"], let then = bare["then_expr"], let other = bare["else_expr"] {
                var taken = facts
                learn(test, true, &taken)
                var untaken = facts
                learn(test, false, &untaken)
                return (fraction(then, taken) ?? .any).joined(fraction(other, untaken) ?? .any)
            }
            if bare.kind == "member_ref_expr", let member = bare.reference, member.name == "magnitude", Fleet.Trap.Standard.declares(member.usr), let base = bare["base"] { return all(base).magnitude }
            if let known = summary(of: bare, facts)?.summary.number { return known }
            guard let callee = Self.callee(bare)?.reference, Fleet.Trap.Standard.declares(callee.usr) else { return nil }
            let arguments = Self.arguments(bare)
            let labels = Self.labels(bare)
            switch callee.name {
            case "min" where Self.chooses(bare) != nil: return all(arguments[0]).lesser(all(arguments[1]))
            case "max" where Self.chooses(bare) != nil: return all(arguments[0]).greater(all(arguments[1]))
            case "minimum" where arguments.count == 2: return all(arguments[0]).least(all(arguments[1]))
            case "maximum" where arguments.count == 2: return all(arguments[0]).negated.least(all(arguments[1]).negated).negated
            case "abs" where arguments.count == 1: return all(arguments[0]).magnitude
            case "rounded": return Self.receiver(bare).flatMap { base in Self.rule(arguments.first).map { all(base).rounded($0) } }

            case "init" where labels == [""]:
                guard let given = arguments.first else { return nil }
                if Width(given.type) == width { return all(given) }
                guard Fleet.Trap.Interval.of(type: given.type) != nil, let range = interval(given, facts), range.high < .max else { return nil }
                return width == .double ? .init(Swift.Double(range.low), Swift.Double(range.high)) : .init(Swift.Double(Swift.Float(range.low)), Swift.Double(Swift.Float(range.high)))

            case "-" where arguments.count == 1: return all(arguments[0]).negated
            case "+", "-", "*", "/": return arguments.count == 2 ? applied(callee.name, arguments[0], arguments[1], facts) : nil
            default: return nil
            }
        }

        func applied(_ sign: Swift.String, _ left: Fleet.Trap.Node, _ right: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Fleet.Trap.Fraction? {
            guard let width = Width(left.type) else { return nil }
            let first = fraction(left, facts) ?? .any
            if sign == "-", let place = key(left, facts), !place.contains("()"), (floored(right, facts) ?? key(right, facts).flatMap { facts.floors[$0] }) == place,
                let second = fraction(right, facts),
                first.isFinite || second.isFinite
            {
                return .init(0, 1)
            }
            guard let whole = first.applying(sign, fraction(right, facts) ?? .any) else { return nil }
            return width == .double ? whole : whole.widened
        }

        func floored(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.String? {
            let bare = Self.bare(node)
            guard Width(bare.type) != nil, let callee = Self.callee(bare)?.reference, callee.name == "rounded", Fleet.Trap.Standard.declares(callee.usr),
                Self.rule(Self.arguments(bare).first) == .down
            else { return nil }
            return Self.receiver(bare).flatMap { key($0, facts) }
        }

        func whole(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            let bare = Self.bare(node)
            guard bare.kind == "call_expr", let callee = Self.callee(bare)?.reference, callee.name == "init", Fleet.Trap.Standard.declares(callee.usr), Self.labels(bare) == ["exactly"],
                bare.type.hasSuffix("SgD"), let type = Fleet.Trap.Interval.of(type: "\(bare.type.dropLast(3))D"), let given = Self.arguments(bare).first,
                Width(given.type) != nil, let name = key(given, facts)
            else { return }
            facts.numbers[name] = (fraction(given, facts) ?? .any).present.from(Swift.Double(type.low)).upTo(Swift.Double(type.high))
        }

        func weigh(_ node: Fleet.Trap.Node, _ truth: Swift.Bool, _ facts: inout Fleet.Trap.Facts) {
            func state(_ node: Fleet.Trap.Node, _ number: Fleet.Trap.Fraction) {
                let bare = Self.bare(node)
                guard number.isKnown, !(bare.kind.hasSuffix("literal_expr")) else { return }
                if let name = key(bare, facts) { facts.numbers[name] = number }
                if bare.kind == "member_ref_expr", bare.reference?.name == "magnitude", let base = bare["base"], !number.isBlank {
                    state(base, (fraction(base, facts) ?? .any).present.from(-number.high).upTo(number.high))
                }
            }
            if node.kind == "member_ref_expr", let member = node.reference, Fleet.Trap.Standard.declares(member.usr), let base = node["base"], Width(base.type) != nil {
                let known = fraction(base, facts) ?? .any
                if member.name == "isFinite", truth { state(base, known.finite) }
                if member.name == "isNaN", !truth { state(base, known.present) }
                return
            }
            guard let callee = Self.callee(node)?.reference, Fleet.Trap.Standard.declares(callee.usr) else { return }
            let arguments = Self.arguments(node)
            if truth, callee.name == "contains", Self.labels(node) == [""], let value = arguments.first, Width(value.type) != nil, let range = Self.receiver(node).map(Self.bare),
                let sign = Self.callee(range)?.reference, Fleet.Trap.Standard.declares(sign.usr), ["...", "..<"].contains(sign.name), Self.arguments(range).count == 2
            {
                let low = fraction(Self.arguments(range)[0], facts) ?? .any
                let high = fraction(Self.arguments(range)[1], facts) ?? .any
                return state(value, (fraction(value, facts) ?? .any).present.from(low.low).upTo(sign.name == "..." ? high.high : high.high.nextDown))
            }
            guard arguments.count == 2, Fleet.Trap.Standard.comparisons.contains(callee.name), Width(arguments[0].type) != nil, Width(arguments[1].type) != nil,
                let sign = truth ? callee.name : Self.negated[callee.name]
            else { return }
            let first = fraction(arguments[0], facts) ?? .any
            let second = fraction(arguments[1], facts) ?? .any
            let isOrdered = truth ? sign != "!=" : sign == "=="
            func less(_ low: Fleet.Trap.Fraction, _ high: Fleet.Trap.Fraction, strict: Swift.Bool) -> (low: Fleet.Trap.Fraction, high: Fleet.Trap.Fraction) {
                let below = isOrdered || !high.isBlank ? low.upTo(strict ? high.high.nextDown : high.high) : low
                let above = isOrdered || !low.isBlank ? high.from(strict ? low.low.nextUp : low.low) : high
                return isOrdered ? (below.present, above.present) : (below, above)
            }
            var (left, right) = (first, second)
            switch sign {
            case "<", "<=": (left, right) = less(first, second, strict: sign == "<")
            case ">", ">=": (right, left) = less(second, first, strict: sign == ">")

            case "==":
                left = first.present.from(second.low).upTo(second.high)
                right = second.present.from(first.low).upTo(first.high)

            default: return
            }
            state(arguments[0], left)
            state(arguments[1], right)
        }

        mutating func sum(_ name: Swift.String, _ number: Fleet.Trap.Fraction?, _ facts: inout Fleet.Trap.Facts) {
            summed.append((name, number ?? .any))
            facts.numbers[name] = number
        }

        func sums(
            _ node: Fleet.Trap.Node,
            _ facts: Fleet.Trap.Facts,
            _ round: (inout Self, inout Fleet.Trap.Facts) -> Swift.Void
        ) -> [Swift.String: Fleet.Trap.Fraction] {
            let changes = changed(node)
            let started = facts.numbers.filter { changes.contains($0.key) && !captured.contains($0.key) && !$0.value.isBlank && $0.value.low.isFinite }
            return holding(started.mapValues { .init($0.low, .infinity) }, in: node, facts, round)
        }

        private func holding(
            _ held: [Swift.String: Fleet.Trap.Fraction],
            in node: Fleet.Trap.Node,
            _ facts: Fleet.Trap.Facts,
            _ round: (inout Self, inout Fleet.Trap.Facts) -> Swift.Void
        ) -> [Swift.String: Fleet.Trap.Fraction] {
            guard !held.isEmpty else { return [:] }
            var trial = self
            trial.summed = []
            var inside = facts
            inside.forget(changed(node))
            inside.numbers.merge(held) { $1 }
            round(&trial, &inside)
            let given = Swift.Dictionary(grouping: trial.summed, by: \.name)
            let writes = written(node)
            let left = held.filter { name, number in
                let numbers = given[name] ?? []
                return numbers.count == writes[name] && numbers.allSatisfy { !$0.number.isBlank && $0.number.low >= number.low }
            }
            return left.count == held.count ? held : holding(left, in: node, facts, round)
        }

        private static func stated(_ text: Swift.String, _ width: Width) -> Fleet.Trap.Fraction? {
            guard let value = Swift.Double(text.filter { $0 != "_" }) else { return nil }
            let isWhole = text.hasPrefix("0x") || value == value.rounded() && value.magnitude < 0x1p53
            let isExact = isWhole && (width == .double || Swift.Double(Swift.Float(value)) == value)
            let number = isExact ? Fleet.Trap.Fraction(value, value) : .init(value.nextDown, value.nextUp)
            return isExact || width == .double ? number : number.widened
        }

        private static func rule(_ node: Fleet.Trap.Node?) -> Swift.FloatingPointRoundingRule? {
            guard let node else { return .toNearestOrAwayFromZero }
            return switch callee(bare(node))?.reference?.name ?? bare(node).reference?.name {
            case "down": .down
            case "up": .up
            case "towardZero": .towardZero
            case "awayFromZero": .awayFromZero
            case "toNearestOrEven": .toNearestOrEven
            case "toNearestOrAwayFromZero": .toNearestOrAwayFromZero
            default: nil
            }
        }
    }
#endif
