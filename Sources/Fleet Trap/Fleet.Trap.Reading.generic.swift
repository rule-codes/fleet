#if Command
    internal import Fleet

    extension Fleet.Trap.Reading {
        mutating func call(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) -> Fleet.Trap.Interval? {
            let callee = Self.callee(node)
            let reference = callee?.reference
            let name = reference?.name ?? ""
            let usr = reference?.usr ?? ""
            let arguments = Self.arguments(node)
            let labels = Self.labels(node)
            if name == "resume", resumes(node, &facts) {
                for argument in arguments { value(argument, &facts) }
                return nil
            }
            var receivers: [Fleet.Trap.Node] = []
            var function = node["fn"].map(Self.bare)
            var subject = ""
            while let applied = function, applied.kind == "dot_syntax_call_expr" || applied.kind == "constructor_ref_call_expr" {
                for receiver in Self.arguments(applied) {
                    subject = receiver.type
                    guard receiver.kind != "type_expr" else { continue }
                    value(receiver, &facts)
                    receivers.append(receiver)
                }
                function = applied["fn"].map(Self.bare)
            }
            if let function, function.kind != "declref_expr" { value(function, &facts) }

            var values: [Fleet.Trap.Interval?] = []
            if name == "&&" || name == "||", arguments.count == 2 {
                values.append(value(arguments[0], &facts))
                var right = facts
                learn(arguments[0], name == "&&", &right)
                narrow(arguments[0], name == "&&", &right)
                values.append(value(arguments[1], &right))
            } else {
                for argument in arguments {
                    let bare = Self.bare(argument)
                    guard bare.kind == "closure_expr" else {
                        values.append(self.values(argument, &facts))
                        continue
                    }
                    once = name == "withLock" || Fleet.Trap.Standard.suspends.contains(name)
                    var inside = facts
                    let given = Fleet.Trap.Index.parameters(bare)
                    if ["map", "compactMap", "flatMap", "forEach", "filter", "allSatisfy", "contains", "first"].contains(name), Fleet.Trap.Standard.declares(usr),
                        given.count == 1, let range = receivers.first.map(Self.bare), range.kind == "binary_expr"
                    {
                        inside.forget([given[0]], fresh: true)
                        span(range, given[0], &inside)
                        spanned = [given[0]]
                    }
                    if name == "init", usr.hasPrefix("s:s11InlineArrayV"), arguments.count == 1, given.count == 1, let size = Self.fixed(node.type),
                        bare["params"]?.all("params").first?.texts["interface_type"] == "$sSiD"
                    {
                        inside.forget([given[0]], fresh: true)
                        inside.ranges[given[0]] = .count
                        inside.set(given[0], below: size)
                        spanned = [given[0]]
                    }
                    if name == "map" || name == "flatMap", Fleet.Trap.Standard.declares(usr), given.count == 1, let whole = receivers.first, whole.type.hasSuffix("SgD"),
                        let same = key(whole, facts), !changing.contains(same)
                    {
                        inside.aliases[given[0]] = same
                        spanned = [given[0]]
                    }
                    let outer = lent
                    for name in given { lent[name] = nil }
                    if Fleet.Trap.Standard.declares(usr) { borrow(bare, name, receivers.first) }
                    defer { lent = outer }
                    if Fleet.Trap.Standard.suspends.contains(name), let given = bare["params"]?.all("params").first?.name { inside.fresh.insert(given) }
                    value(argument, &inside)
                    values.append(nil)
                }
            }
            if let usr = reference?.usr, !Fleet.Trap.Standard.declares(usr), name == "+" || name == "+=", arguments.count == 2,
                Self.bare(arguments[1]).reference?.name == "one", let raised = key(arguments[0], facts), facts.below[raised]?.isEmpty == false
            {
                if name == "+=" { facts.forget([raised]) }
                return nil
            }
            pass(on: node, node["fn"], arguments, facts)
            let given = arguments.contains { $0.kind != "default_argument_expr" } || !receivers.isEmpty
            if callee?.kind != "declref_expr" && callee?.kind != "other_constructor_ref_expr" || usr.isEmpty {
                for argument in arguments { test(argument, &facts) }
                return nil
            }
            if let declaration = index.declarations[usr] {
                let before = calls.count
                defer {
                    let added = calls.dropFirst(before)
                    let total = added.count == 1 && added.allSatisfy { $0.needs == [] && $0.callees.allSatisfy(index.bodied.contains) }
                    for part in receivers + arguments.filter({ !total || $0.kind == "inout_expr" }) { test(part, &facts) }
                }
                if declaration.requirement {
                    let witnesses = index.witnesses(of: usr, on: subject)
                    if let start = node.start, let end = node.end, !witnesses.isEmpty {
                        pass(node, declaration.name, witnesses, arguments, receivers.first, facts, start, end)
                    } else {
                        meet(node, usr, arguments, receivers.first, facts)
                    }
                } else if given, let start = node.start, let end = node.end {
                    pass(node, declaration.name, [usr], arguments, receivers.first, facts, start, end)
                    if node.type != "$sSbD", !node.type.hasSuffix("SgD") { for relation in told(node, true, facts) { facts.take(relation) } }
                }
                let known = interval(node, facts)
                facts.forget((receivers + arguments).filter { $0.kind == "inout_expr" }.reduce(into: []) { $0.formUnion(changed($1)) })
                return known
            }
            if Fleet.Trap.Standard.synchronized(usr, name) || Fleet.Trap.Standard.syntax(usr, name) || Fleet.Trap.Standard.data(usr, name, labels)
                || Fleet.Trap.Standard.outside(usr) || index.shims.contains(usr)
            {
                return nil
            }
            guard Fleet.Trap.Standard.declares(usr) else {
                if !node.implicit { add(.unseen, node, "code with no recorded precondition") }
                return nil
            }
            if let last = arguments.last { lend(node, name, last, receivers.first, labels, facts) }
            if Self.requirement(usr), Self.abstract(subject) || arguments.contains(where: { Self.abstract($0.type) }) {
                demand(node, name, usr, arguments, labels, receivers.first, &facts)
                for part in receivers + arguments { test(part, &facts) }
                return nil
            }
            let read = standard(node, name, arguments, labels, values, receivers, &facts)
            if !Fleet.Trap.Standard.arithmetic.contains(name) {
                facts.forget((receivers + arguments).filter { $0.kind == "inout_expr" }.reduce(into: []) { $0.formUnion(changed($1)) })
            }
            return read
        }

        private func resumes(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) -> Swift.Bool {
            guard let receiver = Self.receiver(node), Self.bare(receiver).kind == "declref_expr", let name = Self.bare(receiver).reference?.name
            else { return false }
            return facts.fresh.remove(name) != nil
        }

        private mutating func standard(
            _ node: Fleet.Trap.Node,
            _ name: Swift.String,
            _ arguments: [Fleet.Trap.Node],
            _ labels: [Swift.String],
            _ values: [Fleet.Trap.Interval?],
            _ receivers: [Fleet.Trap.Node],
            _ facts: inout Fleet.Trap.Facts
        ) -> Fleet.Trap.Interval? {
            let type = Fleet.Trap.Interval.of(type: node.type)
            if let kind = Fleet.Trap.Standard.traps[name] {
                if kind == .precondition || kind == .assertion, name == "precondition" || name == "assert", let body = arguments.first.map(Self.bare)?["single_expr_body"] {
                    if !holds(body, facts) { add(kind, node, "the condition may not hold", stated: true, shown: broken(body, facts), needs: steady(relations(body, true, facts), facts)) }
                    let before = facts
                    narrow(body, true, &facts)
                    enter(body, true, from: before, &facts)
                    learn(body, true, &facts)
                } else {
                    add(kind, node, "it is reached", stated: true, shown: facts.path, needs: facts.unless)
                }
                return nil
            }
            if Fleet.Trap.Standard.arithmetic.contains(name) {
                let result = arithmetic(node, name, arguments, values, &facts)
                if name.count == 2, let target = arguments.first { kept(node, target, nil, facts) }
                return result
            }
            if name == "..<" || name == "..." {
                if arguments.count == 2, !node.implicit, !ordered(arguments[0], arguments[1], facts) {
                    add(.range, node, "the lower bound may pass the upper", shown: crossed(arguments[0], arguments[1], facts))
                    for argument in arguments { test(argument, &facts) }
                }
                return nil
            }
            if name == "abs", let given = arguments.first, let value = values.first.flatMap(\.self), let whole = Fleet.Trap.Interval.of(type: given.type) {
                if value.low <= whole.low, whole.low < 0 { add(.arithmetic, node, "the smallest value has no negation", shown: lowest(given, whole, facts)) }
                return .init(0, Swift.max(value.high, Fleet.Trap.Interval.opposite(value.low)))
            }
            if name == "abs", let given = arguments.first, isFraction(given.type) { return nil }
            if let read = pointer(node, name, arguments, labels, values, receivers.first, facts) { return read ?? type }
            if name == "init" { return initialize(node, arguments, labels, values, &facts) }
            if name == "insert", labels == ["", "at"], arguments.last.flatMap(Self.literal) == .exactly(0) { return nil }
            if name == "remove", labels == ["at"], let base = receivers.first, let collection = searched(base, facts), let position = arguments.first,
                within(position, values.first.flatMap(\.self), collection, slice: base.type.hasPrefix("$ss10ArraySliceV"), facts)
            {
                return nil
            }
            if let place = Fleet.Trap.Standard.counted(name, labels), let (given, known) = Self.pair(at: place, arguments, values) {
                if let count = known, count.low >= 0, count.high <= Fleet.Trap.Interval.bound || !name.hasPrefix("with") { return nil }
                let below = known.map { $0.low >= 0 } != true
                let reason = below ? "a count may be negative" : "the count may be more than memory holds"
                add(.precondition, node, reason, shown: below ? negative(given, facts) : nil)
                for argument in arguments { test(argument, &facts) }
                return nil
            }
            if let position = zip(labels, arguments).first(where: { $0.0 == "at" })?.1 {
                let shown = receivers.first.flatMap { base in writing(base) { $0.missing(base, position, facts) } }
                add(.index, node, "the index may be out of bounds", shown: shown)
                for argument in arguments { test(argument, &facts) }
                return nil
            }
            if Fleet.Trap.Standard.countTaking.contains(name) {
                if let given = arguments.first, given.kind != "default_argument_expr", let known = values.first.flatMap(\.self), known.low < 0, !labels.contains("while") {
                    add(.precondition, node, "a count may be negative", shown: negative(given, facts))
                    test(given, &facts)
                }
                return nil
            }
            if name == "index", labels == ["after"], let collection = receivers.first.flatMap({ searched($0, facts) }),
                let position = arguments.first.flatMap({ key($0, facts) }), facts.isBelow(position, "\(collection).endIndex")
            {
                return nil
            }
            if name == "quotientAndRemainder", labels == ["dividingBy"], let dividend = receivers.first, let given = arguments.first {
                if let divisor = values.first.flatMap(\.self), divisor.low > 0 || divisor.high < -1 { return nil }
                let whole = Fleet.Trap.Interval.of(type: dividend.type)
                if let whole, let number = interval(dividend, facts), divides(number, whole, by: given, facts) { return nil }
                let shown = overflow("/", dividend, given, whole, facts)
                add(.arithmetic, node, differs(given, from: 0, facts) ? "the result may not fit" : "the divisor may be zero", shown: shown)
                for argument in arguments { test(argument, &facts) }
                return nil
            }
            if Fleet.Trap.Standard.removing.contains(name) {
                let collection = receivers.first.flatMap { key($0, facts) }
                if let taken = arguments.first, let collection, fits(taken, in: "\(collection).count", facts) { return nil }
                let least = collection.flatMap { facts.ranges["\($0).count"]?.low } ?? 0
                let removed = arguments.first.map { Self.literal($0)?.high ?? Swift.Int128.max } ?? 1
                let affix = collection.flatMap { facts.ranges["\($0).hasSuffix"]?.low ?? facts.ranges["\($0).hasPrefix"]?.low } ?? 0
                if Swift.max(least, affix) < removed {
                    let one = arguments.first.map { Self.literal($0) != nil } != false
                    let shown = one ? receivers.first.flatMap { base in writing(base) { $0.empty(base, facts) } } : nil
                    add(.precondition, node, "the collection may be too short", shown: shown)
                }
                return nil
            }
            if name == "stride" {
                if let known = values.last.flatMap(\.self), known.low > 0 || known.high < 0 { return nil }
                if let step = arguments.last, differs(step, from: 0, facts) { return nil }
                let step = arguments.last.flatMap { reach($0, facts) }
                add(.precondition, node, "the step may be zero", shown: step.flatMap { $0.holds(0) ? $0.roots : nil })
                return nil
            }
            let replaces = Self.callee(Self.bare(node))?.reference?.usr.hasPrefix("s:Sm17_StringProcessingSQ7ElementRpzrlE9replacing_4with") == true
            if name == "split" || replaces, let place = labels.firstIndex(of: replaces ? "maxReplacements" : "maxSplits"), let (given, known) = Self.pair(at: place, arguments, values) {
                if given.kind == "default_argument_expr" { return nil }
                if known.map({ $0.low >= 0 }) != true { add(.precondition, node, "a count may be negative", shown: negative(given, facts)) }
                return nil
            }
            if name == "distance", let base = receivers.first, ["$sSS", "$sSs"].contains(where: { base.type.hasPrefix($0) }) {
                if !arguments.allSatisfy({ Self.edge($0, of: base) }) {
                    add(.index, node, "an index may be out of bounds", shown: arguments.compactMap { open($0, facts) }.first)
                }
                return nil
            }
            if name == "extracting" || name == "swapAt", let base = receivers.first, let collection = searched(base, facts), !arguments.isEmpty {
                let slice = Self.bare(base).kind == "subscript_expr" || base.type.hasPrefix("$ss10ArraySliceV")
                if let outside = zip(arguments, values).first(where: { !within($0, $1, collection, slice: slice, facts) }) {
                    add(.index, node, "the index may be out of bounds", shown: missing(base, outside.0, facts))
                    for argument in arguments { test(argument, &facts) }
                }
                return nil
            }
            if name == "negate", let base = receivers.first, Self.isFraction(base.type) { return nil }
            if name == "sleep", awaits(arguments, labels, facts) { return nil }
            guard Fleet.Trap.Standard.total.contains(name) else {
                if !node.implicit { add(.unseen, node, "the standard library records no precondition") }
                return nil
            }
            if name == "count", let type { return .init(0, Swift.min(type.high, Fleet.Trap.Interval.bound)) }
            if name == "??", let known = interval(node, facts) { return known }
            let bounds = values.compactMap { $0 }
            if name == "&", let type, let mask = bounds.map(\.high).filter({ $0 >= 0 }).min() {
                return .init(0, Swift.min(mask, type.high))
            }
            if name == "<<" { return interval(node, facts) }
            if name == ">>", let type, bounds.count == 2, bounds[0].low >= 0, bounds[1].low >= 0, bounds[1].low == bounds[1].high,
                bounds[1].low < 64
            {
                return .init(Swift.max(type.low, 0), bounds[0].high >> bounds[1].low)
            }
            if name == "min", bounds.count == 2 {
                return .init(Swift.min(bounds[0].low, bounds[1].low), Swift.min(bounds[0].high, bounds[1].high))
            }
            if name == "max", bounds.count == 2 {
                return .init(Swift.max(bounds[0].low, bounds[1].low), Swift.max(bounds[0].high, bounds[1].high))
            }
            return nil
        }

        static func generic(_ type: Swift.String) -> Swift.Bool {
            guard type.hasPrefix("$s") else { return false }
            var name = type.dropFirst(2)
            if name.hasSuffix("D") { name = name.dropLast() }
            return name == "x" || name == "q_" || name.hasPrefix("qd_") || (name.hasPrefix("q") && name.hasSuffix("_"))
        }

        static func isFraction(_ type: Swift.String) -> Swift.Bool {
            ["Sd", "Sf", "s7Float16V", "s7Float80V", "14CoreFoundation7CGFloatV", "10Foundation7CGFloatV"].contains(Fleet.Trap.Handed.unmarked(type))
        }

        static func pair(
            at place: Swift.Int,
            _ arguments: [Fleet.Trap.Node],
            _ values: [Fleet.Trap.Interval?]
        ) -> (argument: Fleet.Trap.Node, value: Fleet.Trap.Interval?)? {
            zip(arguments, values).enumerated().first { $0.offset == place }.map { ($0.element.0, $0.element.1) }
        }

        private mutating func initialize(
            _ node: Fleet.Trap.Node,
            _ arguments: [Fleet.Trap.Node],
            _ labels: [Swift.String],
            _ values: [Fleet.Trap.Interval?],
            _ facts: inout Fleet.Trap.Facts
        ) -> Fleet.Trap.Interval? {
            let type = Fleet.Trap.Interval.of(type: node.type)
            let same = labels == [""] && arguments.first.flatMap { given in type.flatMap { Fleet.Trap.Interval.of(type: given.type)?.within($0) } } == true
            defer { if !same { for argument in arguments { test(argument, &facts) } } }
            if labels.contains("uniqueKeysWithValues") { add(.precondition, node, "two keys may be equal", shown: arguments.first.flatMap { open($0, facts) }) }
            for (label, (given, known)) in zip(labels, zip(arguments, values))
            where ["count", "capacity", "byteCount"].contains(label) && known.map({ $0.low >= 0 }) != true {
                add(.precondition, node, "the count may be negative", shown: negative(given, facts))
            }
            if labels == ["ascii"], let given = arguments.first, !Self.constant(given) {
                add(.precondition, node, "the character may not be ASCII", shown: open(given, facts))
            }
            if let code = Self.literal(node) { return code }
            if labels.contains("unsafeUninitializedCapacity") { add(.unseen, node, "memory the closure fills") }
            if node.type == "$sSJD", let given = arguments.first, given.type == "$sSSD" { add(.precondition, node, "the string may hold other than one character", shown: open(given, facts)) }
            let known = values.first.flatMap(\.self)
            if let type, labels == ["clamping"], let known { return known.clipped(type) }
            guard let type, let given = arguments.first, labels == [""] else { return nil }
            let source = given.type
            if Self.abstract(source) {
                add(.conversion, node, "the value may not fit", shown: open(given, facts))
                return nil
            }
            if source == "$ss7UnicodeO6ScalarVD" { return nil }
            if Self.isFraction(source) {
                if let range = fraction(given, facts)?.truncated, range.within(type) { return range }
                add(.conversion, node, "the number may not fit, or be no number", shown: number(given, facts))
                return nil
            }
            guard let known, Fleet.Trap.Interval.of(type: source) != nil else {
                add(.conversion, node, "the value may not fit", shown: open(given, facts))
                return nil
            }
            let wide = source == "$ss7UInt128VD" && node.type != source && known.high == Swift.Int128.max
            guard known.within(type), !wide else {
                let reach = reach(given, facts)
                let place = key(given, facts)
                var needs: Swift.Set<Fleet.Trap.Relation> = []
                if let place, !wide {
                    if known.low < type.low { needs.insert(.from(place, type.low)) }
                    if known.high > type.high { needs.insert(.upTo(place, type.high)) }
                    if needs.allSatisfy(facts.proves) { return known.clipped(type) }
                }
                add(
                    .conversion,
                    node,
                    "the value may not fit",
                    shown: reach.flatMap { $0.leaves(type) || wide && $0.high == .max ? $0.roots : nil },
                    needs: place == nil || wide ? nil : steady(needs, facts)
                )
                if let place, !wide { for relation in needs where Swift.Int128(place) == nil { facts.take(relation) } }
                return known.clipped(type)
            }
            return known
        }

        private mutating func arithmetic(
            _ node: Fleet.Trap.Node,
            _ name: Swift.String,
            _ arguments: [Fleet.Trap.Node],
            _ values: [Fleet.Trap.Interval?],
            _ facts: inout Fleet.Trap.Facts
        ) -> Fleet.Trap.Interval? {
            guard let first = arguments.first else { return nil }
            let operand = first.type
            if isFraction(operand) {
                if name.count == 2, arguments.count == 2, let target = key(first, facts) {
                    let number = applied(Swift.String(name.prefix(1)), first, arguments[1], facts)
                    facts.forget([target])
                    sum(target, number, &facts)
                }
                return nil
            }
            let whole = Fleet.Trap.Interval.of(type: operand)
            let duration = operand.hasPrefix("$ss8DurationV")
            let abstract = Self.generic(operand)
            guard whole != nil || duration || abstract else { return nil }
            if duration, node.type == "$sSdD" { return nil }
            if arguments.count == 1 {
                guard name == "-" else { return nil }
                if let value = values.first.flatMap(\.self), let whole, value.low > whole.low {
                    return .init(Fleet.Trap.Interval.opposite(value.high), Fleet.Trap.Interval.opposite(value.low))
                }
                add(.arithmetic, node, "the smallest value has no negation", shown: whole.flatMap { lowest(first, $0, facts) })
                return nil
            }
            let compound = name.count == 2
            let sign = Swift.String(name.prefix(1))
            let left = values.first.flatMap(\.self)
            let target = key(first, facts)
            let right = values.last.flatMap(\.self)
            var result: Fleet.Trap.Interval?
            if whole != nil, let left, let right { result = left.applying(sign, right) }
            let divided = sign == "/" || sign == "%"
            if divided, result == nil, let whole, let left, let right, divides(left, whole, by: arguments[1], facts) {
                result = left.divided(sign, by: right).clipped(whole)
            }
            if compound { store(first, result.flatMap { known in whole.map { known.clipped($0) } }) }
            if sign == "-", whole?.low == 0, let left, let low = target, let high = key(arguments[1], facts), facts.isAtMost(high, low) { result = .init(0, left.high) }
            if compound, sign == "+" || sign == "-", let whole, whole.high > Swift.Int128(Swift.Int32.max), Self.literal(arguments[1]) != nil,
                let counted = Self.bare(first).reference?.usr,
                index.counters.contains(counted), sign == "+" || whole.low < 0
            {
                if let target { move(target, sign, arguments[1], &facts) }
                return nil
            }
            if let whole, let inside = result, inside.within(whole) {
                if compound, let target {
                    move(target, sign, arguments[1], &facts)
                    facts.ranges[target] = inside
                }
                return inside
            }
            let shown = compound ? writing(first) { $0.overflow(sign, first, arguments[1], whole, facts) } : overflow(sign, first, arguments[1], whole, facts)
            add(
                .arithmetic,
                node,
                divided && !differs(arguments[1], from: 0, facts) ? "the divisor may be zero" : "the result may not fit",
                shown: shown,
                needs: room(sign, first, arguments[1], whole, facts)
            )
            for key in mentions(first, facts).union(mentions(arguments[1], facts)) { facts.limits[key, default: .init()].step = true }
            if compound, let target { move(target, sign, arguments[1], &facts) }
            return result.flatMap { known in whole.map { known.clipped($0) } } ?? whole
        }

        private func room(
            _ sign: Swift.String,
            _ left: Fleet.Trap.Node,
            _ right: Fleet.Trap.Node,
            _ type: Fleet.Trap.Interval?,
            _ facts: Fleet.Trap.Facts
        ) -> Swift.Set<Fleet.Trap.Relation>? {
            guard let type, sign == "+" || sign == "-", let step = Self.literal(right)?.low, step >= 0, let place = key(left, facts) else { return nil }
            let edge = sign == "+" ? Fleet.Trap.Interval.sum(type.high, -step) : Fleet.Trap.Interval.sum(type.low, step)
            return steady([sign == "+" ? .upTo(place, edge) : .from(place, edge)], facts)
        }

        private func move(_ target: Swift.String, _ sign: Swift.String, _ step: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            let one = Self.literal(step) == .exactly(1)
            let falls = sign == "-" && interval(step, facts).map { $0.low >= 0 } == true
            let above = facts.below[target] ?? []
            let most = facts.atMost[target] ?? []
            facts.forget([target])
            if sign == "+", one { for bound in above { facts.set(target, atMost: bound) } }
            if falls { for bound in above.union(most) where bound != target { facts.set(target, atMost: bound) } }
        }
    }
#endif
