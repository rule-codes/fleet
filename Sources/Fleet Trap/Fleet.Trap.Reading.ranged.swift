#if Command
    internal import Fleet

    extension Fleet.Trap.Reading {
        func raise(_ key: Swift.String, to low: Swift.Int128, _ facts: inout Fleet.Trap.Facts) {
            let known = facts.ranges[key] ?? .count
            facts.ranges[key] = .init(Swift.max(known.low, low), Swift.max(known.high, low))
        }

        private func single(_ node: Fleet.Trap.Node) -> Fleet.Trap.Node? {
            let bare = Self.bare(node)
            return bare["single_expr_body"] ?? bare["body"].flatMap { $0.all("elements").count == 1 ? $0["elements"]?["result"] : nil }
        }

        func interval(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Fleet.Trap.Interval? {
            if let literal = Self.literal(node) { return literal }
            let bare = Self.bare(node)
            if let spelled = key(bare, facts), let known = facts.ranges[spelled] {
                return Fleet.Trap.Interval.of(type: bare.type).map { known.clipped($0) } ?? known
            }
            if between(bare, facts) { return Self.elapsed }
            if bare.kind == "member_ref_expr", let reference = bare.reference, let known = property(bare, reference.name, reference.usr) {
                return known
            }
            var whole = Fleet.Trap.Interval.of(type: bare.type)
            if let type = whole, let known = summary(of: bare, facts)?.summary.range { whole = known.clipped(type) }
            let arguments = Self.arguments(bare)
            if Self.callee(bare)?.reference?.name == "??", arguments.count == 2,
                Self.callee(Self.bare(arguments[0]))?.reference?.name == "map",
                let mapped = Self.arguments(Self.bare(arguments[0])).first.flatMap({ single($0) }),
                let other = single(arguments[1]), let first = interval(mapped, facts), let second = interval(other, facts)
            {
                return first.joined(second)
            }
            guard let whole, let sign = Self.callee(bare)?.reference?.name else { return whole }
            if let scale = Self.scale(bare), let count = arguments.first.flatMap({ interval($0, facts) }), let result = count.applying("*", .exactly(scale)) { return result }
            if sign == "init", arguments.count == 1, Self.labels(bare) == [""], Fleet.Trap.Interval.of(type: arguments[0].type) != nil,
                let inner = interval(arguments[0], facts), inner.within(whole)
            {
                return inner
            }
            if sign == "init", Self.labels(bare) == ["clamping"], Self.callee(bare)?.reference.map({ Fleet.Trap.Standard.declares($0.usr) }) == true,
                let inner = arguments.first.flatMap({ interval($0, facts) })
            {
                return inner.clipped(whole)
            }
            if arguments.count == 2, ["&", "|", "^"].contains(sign), let left = interval(arguments[0], facts), let right = interval(arguments[1], facts),
                let result = left.masked(sign, right), result.within(whole)
            {
                return result
            }
            if let choice = Self.choice(bare), let left = interval(choice.first, facts), let right = interval(choice.last, facts) {
                return choice.name == "min"
                    ? .init(Swift.min(left.low, right.low), Swift.min(left.high, right.high)) : .init(Swift.max(left.low, right.low), Swift.max(left.high, right.high))
            }
            if sign == "&", arguments.count == 2,
                let mask = [interval(arguments[0], facts), interval(arguments[1], facts)].compactMap({ $0.flatMap { $0.low >= 0 ? $0.high : nil } }).min()
            {
                return .init(0, Swift.min(mask, whole.high))
            }
            if sign == "<<", arguments.count == 2, let left = interval(arguments[0], facts), let places = interval(arguments[1], facts), left.low >= 0, places.low >= 0,
                places.high < 127, let result = left.applying("*", .init(1 << places.low, 1 << places.high)), result.within(whole)
            {
                return result
            }
            if Fleet.Trap.Standard.arithmetic.contains(sign), arguments.count == 2, let left = interval(arguments[0], facts),
                let right = interval(arguments[1], facts), let result = left.applying(sign, right), result.within(whole)
            {
                return result
            }
            return whole
        }

        func learn(_ node: Fleet.Trap.Node, _ truth: Swift.Bool, _ facts: inout Fleet.Trap.Facts) {
            let bare = Self.bare(node)
            if bare.kind == "autoclosure_expr", let body = bare["single_expr_body"] {
                return learn(body, truth, &facts)
            }
            weigh(bare, truth, &facts)
            for relation in told(bare, truth, facts) { facts.take(relation) }
            if !truth, bare.kind == "member_ref_expr", let member = bare.reference, member.name == "isFull", Fleet.Trap.Standard.declares(member.usr),
                let span = bare["base"].flatMap({ key($0, facts) })
            {
                facts.take(.from("\(span).freeCapacity", 1))
                return
            }
            if bare.kind == "member_ref_expr", bare.reference?.name == "isEmpty", let base = bare["base"], let collection = key(base, facts) {
                if truth { facts.ranges["\(collection).count"] = .exactly(0) } else { raise("\(collection).count", to: 1, &facts) }
                return
            }
            guard let sign = Self.callee(bare)?.reference?.name else { return }
            let arguments = Self.arguments(bare)
            if truth, let range = Self.ranged(bare), let name = arguments.first.flatMap({ key($0, facts) }), Swift.Int128(name) == nil { return bounded(name, range, &facts) }
            if truth, sign == "hasSuffix" || sign == "hasPrefix", let text = arguments.first.flatMap({ Self.bare($0).texts["value"] }) {
                if let collection = Self.receiver(bare).flatMap({ key($0, facts) }) {
                    facts.ranges["\(collection).\(sign)"] = .exactly(Swift.Int128(text.count))
                }
                return
            }
            if truth, let base = Self.indexed(bare), let collection = key(base, facts), let place = arguments.first, let position = key(place, facts) {
                facts.set("\(collection).startIndex", atMost: position)
                facts.set(position, below: "\(collection).endIndex")
                if let size = Self.fixed(base.type) {
                    facts.set(position, below: size)
                    facts.take(.from(position, 0))
                }
                if Self.sized(base.type), Fleet.Trap.Interval.of(type: place.type) != nil { facts.take(.from(position, 0)) }
                return
            }
            if sign == "!", arguments.count == 1 { return learn(arguments[0], !truth, &facts) }
            guard arguments.count == 2 else { return }
            if sign == "&&" || sign == "||" {
                guard (sign == "&&") == truth else { return }
                learn(arguments[0], truth, &facts)
                learn(arguments[1], truth, &facts)
                return
            }
            let negated = ["<": ">=", ">=": "<", ">": "<=", "<=": ">", "==": "!=", "!=": "=="]
            guard var relation = negated[sign] else { return }
            if truth { relation = sign }
            if !truth, isFraction(arguments[0].type), arguments.contains(where: { fraction($0, facts)?.isBlank ?? true }) { return }
            var left = arguments[0]
            var right = arguments[1]
            if Self.bare(right).kind == "nil_literal_expr" || Self.bare(left).kind == "nil_literal_expr" {
                let value = Self.bare(right).kind == "nil_literal_expr" ? left : right
                if relation == "!=", let spelled = key(value, facts) { facts.present.insert(spelled) }
                if relation == "!=" { for relation in told(value, true, facts) { facts.take(relation) } }
                return
            }
            if relation == ">" || relation == ">=" {
                swap(&left, &right)
                relation = relation == ">" ? "<" : "<="
            }
            let a = key(left, facts)
            let b = key(right, facts)
            let x = interval(left, facts)
            let y = interval(right, facts)
            switch relation {
            case "<":
                if let a, let b {
                    facts.set(a, below: b)
                    if let plus = a.lastIndex(of: "+"), let step = Swift.Int128(a[a.index(after: plus)...]), step >= 0 {
                        facts.set(Swift.String(a[..<plus]), below: b)
                    }
                }
                if let a, let x, let y, Self.literal(left) == nil { facts.ranges[a] = .init(x.low, Swift.min(x.high, Fleet.Trap.Interval.sum(y.high, -1))) }
                if let b, let x, let y, Self.literal(right) == nil { facts.ranges[b] = .init(Swift.max(y.low, Fleet.Trap.Interval.sum(x.low, 1)), y.high) }

            case "<=":
                if let a, let b { facts.set(a, atMost: b) }
                if let a, let x, let y, Self.literal(left) == nil { facts.ranges[a] = .init(x.low, Swift.min(x.high, y.high)) }
                if let b, let x, let y, Self.literal(right) == nil { facts.ranges[b] = .init(Swift.max(y.low, x.low), y.high) }

            case "==":
                if let a, let b {
                    facts.set(a, atMost: b)
                    facts.set(b, atMost: a)
                }
                if let a, let x, let y, Self.literal(left) == nil { facts.ranges[a] = .init(Swift.max(x.low, y.low), Swift.min(x.high, y.high)) }
                if let b, let x, let y, Self.literal(right) == nil { facts.ranges[b] = .init(Swift.max(x.low, y.low), Swift.min(x.high, y.high)) }

            default:
                if let a, let b { facts.take(.apart(a, b)) }
                for (name, own, other) in [(a, x, y), (b, y, x)] {
                    guard let name, let other, other.low == other.high else { continue }
                    facts.set(name, isNot: other.low)
                    if let own, own.low == other.low {
                        let next = Fleet.Trap.Interval.sum(own.low, 1)
                        facts.ranges[name] = .init(next, Swift.max(own.high, next))
                    }
                }
            }
        }

        func differs(_ node: Fleet.Trap.Node, from value: Swift.Int128, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            if let known = interval(node, facts), known.low > value || known.high < value { return true }
            return key(node, facts).map { facts.isNot($0, value) } == true
        }

        func divides(_ number: Fleet.Trap.Interval, _ type: Fleet.Trap.Interval, by divisor: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            differs(divisor, from: 0, facts) && (type.low == 0 || number.low > type.low || differs(divisor, from: -1, facts))
        }

        static func ranged(_ node: Fleet.Trap.Node) -> Fleet.Trap.Node? {
            guard callee(node)?.reference?.name == "contains", labels(node) == [""], let range = receiver(node).map(bare), range.kind == "binary_expr",
                arguments(node).first.flatMap({ Fleet.Trap.Interval.of(type: $0.type) }) != nil, let sign = callee(range)?.reference?.name, sign == "..<" || sign == "..."
            else { return nil }
            return range
        }

        private static func indexed(_ node: Fleet.Trap.Node) -> Fleet.Trap.Node? {
            guard let callee = callee(node)?.reference, callee.name == "contains", labels(node) == [""], Fleet.Trap.Standard.declares(callee.usr),
                let indices = receiver(node).map(bare), indices.kind == "member_ref_expr", let member = indices.reference, member.name == "indices",
                Fleet.Trap.Standard.declares(member.usr)
            else { return nil }
            return indices["base"]
        }

        private func bounded(_ name: Swift.String, _ range: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            let bounds = Self.arguments(range)
            var inside = facts
            span(range, name, &inside)
            if let known = inside.ranges[name] {
                facts.take(.from(name, known.low))
                facts.take(.upTo(name, known.high))
            }
            if let high = bounds.last.flatMap({ key($0, facts) }), Swift.Int128(high) == nil {
                facts.take(Self.callee(range)?.reference?.name == "..<" ? .below(name, high) : .most(name, high))
            }
            if let low = bounds.first.flatMap({ key($0, facts) }), Swift.Int128(low) == nil { facts.take(.most(low, name)) }
        }

        func holds(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            let bare = Self.bare(node)
            if bare.kind == "autoclosure_expr", let body = bare["single_expr_body"] { return holds(body, facts) }
            if bare.kind == "boolean_literal_expr" { return bare.texts["value"] == "true" }
            if let needs = relations(bare, true, facts), needs.allSatisfy(facts.proves) { return true }
            guard let sign = Self.callee(bare)?.reference?.name else { return false }
            let arguments = Self.arguments(bare)
            guard arguments.count == 2 else { return false }
            if sign == "&&" { return holds(arguments[0], facts) && holds(arguments[1], facts) }
            guard let x = interval(arguments[0], facts), let y = interval(arguments[1], facts) else { return false }
            switch sign {
            case "<": return x.high < y.low
            case "<=": return x.high <= y.low
            case ">": return x.low > y.high
            case ">=": return x.low >= y.high
            case "==": return x.low == x.high && x == y
            case "!=": return x.high < y.low || y.high < x.low
            default: return false
            }
        }
    }
#endif
