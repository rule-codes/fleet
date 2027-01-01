#if Command
    internal import Fleet

    extension Fleet.Trap.Reading {
        mutating func block(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            for element in node.all("elements") {
                let changes = lasting(element)
                let steps = assigned.count
                value(element, &facts)
                let walks = element.kind == "call_expr" && Self.callee(element)?.reference?.name == "formIndex" && assigned.count == steps + 1
                let settled = ["assign_expr", "binary_expr", "pattern_binding_decl", "while_stmt", "repeat_while_stmt", "for_each_stmt"]
                let assigns = walks || settled.contains(element.kind)
                if !assigns { keep(&facts, across: element, changes) }
                if element.kind == "pattern_binding_decl" { facts.forget(changes) }
                if element.kind == "binary_expr", let last = Self.arguments(element).last { facts.forget(changed(last)) }
            }
        }

        private func lasting(_ node: Fleet.Trap.Node) -> Swift.Set<Swift.String> {
            guard node.kind == "guard_stmt" || node.kind == "if_stmt" else { return changed(node) }
            let ways = [node["body"], node["then_stmt"], node["else_stmt"]].compactMap { $0 }.filter { !leaves($0) }
            return (node.all("conditions") + ways).reduce(into: []) { $0.formUnion(changed($1)) }
        }

        private func keep(_ facts: inout Fleet.Trap.Facts, across node: Fleet.Trap.Node, _ changes: Swift.Set<Swift.String>) {
            var counters: [Swift.String: Fleet.Trap.Interval] = [:]
            var rising: [Swift.String: Swift.Bool] = [:]
            var other: Swift.Set<Swift.String> = []
            func visit(_ node: Fleet.Trap.Node) {
                if node.kind == "binary_expr", let sign = Self.callee(node)?.reference?.name, sign == "+=" || sign == "-=" {
                    let arguments = Self.arguments(node)
                    if arguments.count == 2, let name = key(arguments[0], .init()) {
                        if let step = Self.literal(arguments[1]), step.low >= 0, step.high <= 65536 {
                            let up = sign == "+="
                            if let before = rising[name], before != up { other.insert(name) }
                            rising[name] = up
                        } else {
                            other.insert(name)
                        }
                        return
                    }
                }
                if node.kind == "assign_expr", let target = node["dest"], let name = key(target, .init()) { other.insert(name) }
                if node.kind == "inout_expr", let inner = node["sub_expr"], let name = key(inner, .init()) { other.insert(name) }
                for child in node.children { visit(child) }
            }
            visit(node)
            for (name, up) in rising where !other.contains(name) {
                guard let known = facts.ranges[name] else { continue }
                let bound = Fleet.Trap.Interval.bound
                counters[name] = up ? .init(known.low, Fleet.Trap.Interval.sum(known.high, bound)) : .init(Fleet.Trap.Interval.sum(known.low, Fleet.Trap.Interval.opposite(bound)), known.high)
            }
            facts.forget(changes)
            facts.fresh = facts.fresh.filter { !names($0, in: node) }
            for (name, range) in counters { facts.ranges[name] = range }
        }

        private func names(_ name: Swift.String, in node: Fleet.Trap.Node) -> Swift.Bool {
            if node.kind == "declref_expr", node.reference?.name == name { return true }
            return node.children.contains { names(name, in: $0) }
        }

        func leaves(_ node: Fleet.Trap.Node) -> Swift.Bool {
            if node.kind == "if_stmt" {
                guard let then = node["then_stmt"], let other = node["else_stmt"] else { return false }
                return leaves(then) && leaves(other)
            }
            guard node.kind == "brace_stmt" else {
                return ["return_stmt", "throw_stmt", "break_stmt", "continue_stmt", "fail_stmt"].contains(node.kind) || node.type == "$ss5NeverOD"
            }
            return node.all("elements").last.map(leaves) == true
        }

        private mutating func condition(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            if node.kind == "pattern" {
                guard let initial = node["initializer"] else { return }
                let first = facts
                let values = values(initial, &facts)
                let before = facts
                let needed = told(initial, true, facts)
                facts.path = open(initial, facts).flatMap { roots in facts.path.map { $0.union(roots) } }
                test(initial, &facts)
                if let pattern = node["pattern"] { take(pattern, from: initial, carried(initial, before) == nil ? before : first, &facts) }
                if node["pattern"]?.kind == "pattern_optional_some" { whole(initial, &facts) }
                guard let pattern = node["pattern"], let name = Self.bound(pattern) else { return }
                let known = bounds(of: initial, facts)
                facts.forget([name], fresh: true)
                take(known, for: name, &facts)
                for relation in needed + (Self.exact(Self.bare(initial)) ? Swift.Array(present(initial, before) ?? []) : []) { facts.take(relation) }
                if !changing.contains(name), carried(initial, before) != nil || Self.exact(Self.bare(initial)), let same = key(initial, before) {
                    facts.aliases[name] = same
                } else if let known = summary(of: initial, before)?.summary.range {
                    facts.ranges[name] = known
                }
                if pattern.kind == "pattern_optional_some" {
                    found(name, in: initial, &facts)
                    if let spelled = key(initial, facts) { facts.present.insert(spelled) }
                    let bare = Self.bare(initial)
                    if bare.kind == "member_ref_expr", let member = bare.reference?.name, ["first", "last"].contains(member),
                        let base = bare["base"], let collection = key(base, facts)
                    {
                        raise("\(collection).count", to: 1, &facts)
                    }
                }
                if let values, facts.aliases[name] == nil { facts.ranges[name] = values }
                let read = Self.bare(initial)
                if read.kind == "member_ref_expr", let member = read.reference, Fleet.Trap.Standard.declares(member.usr), let known = Fleet.Trap.Standard.values[member.name] {
                    facts.ranges[name] = known
                }
                return
            }
            value(node, &facts)
            learn(node, true, &facts)
            let before = facts
            narrow(node, true, &facts)
            enter(node, true, from: before, &facts)
        }

        private func untaken(_ conditions: [Fleet.Trap.Node], _ facts: inout Fleet.Trap.Facts) {
            let before = facts
            if conditions.count == 1, conditions[0].kind != "pattern" {
                learn(conditions[0], false, &facts)
                narrow(conditions[0], false, &facts)
                enter(conditions[0], false, from: before, &facts)
                return
            }
            for condition in conditions {
                if condition.kind == "pattern" { condition["initializer"].map { test($0, &facts) } } else { narrow(condition, nil, &facts) }
            }
            let ways = conditions.lazy.compactMap { condition in
                condition.kind == "pattern" ? condition["initializer"].flatMap { vanishes($0, before) } : reaches(condition, false, before)
            }
            facts.path = before.path.flatMap { path in ways.first.map { path.union($0) } }
        }

        private func found(_ name: Swift.String, in initial: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            let bare = Self.bare(initial)
            guard let sign = Self.callee(bare)?.reference?.name, let base = Self.receiver(bare), let collection = searched(base, facts) else { return }
            let end = "\(collection).endIndex"
            if sign == "firstRange" {
                facts.set("\(name).lowerBound", atMost: "\(name).upperBound")
                facts.set("\(name).upperBound", atMost: end)
            }
            guard ["firstIndex", "lastIndex"].contains(sign) else { return }
            facts.set(name, below: end)
            let searched = Self.bare(base)
            let whole = (searched.kind == "subscript_expr" ? searched["base"] : searched).map(Self.bare)
            if whole?.type.hasPrefix("$sSa") == true || whole?.type.hasPrefix("$ss10ArraySliceV") == true { facts.ranges[name] = .count }
            if whole?.type.hasPrefix("$sSa") == true {
                facts.set(name, below: "\(collection).count")
            }
            if searched.kind == "subscript_expr", let range = Self.arguments(searched).first.map(Self.bare), range.kind == "postfix_unary_expr",
                let start = Self.arguments(range).first.flatMap({ key($0, facts) })
            {
                facts.set(start, atMost: name)
            }
        }

        static func bound(_ pattern: Fleet.Trap.Node) -> Swift.String? {
            if pattern.kind == "pattern_named" { return pattern.name }
            return pattern["sub_pattern"].flatMap(bound)
        }

        mutating func branch(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            let conditions = node.all("conditions")
            var taken = facts
            for element in conditions { condition(element, &taken) }
            var other = facts
            untaken(conditions, &other)
            if conditions.count == 1, conditions[0].kind != "pattern" {
                taken.unless = steady(relations(conditions[0], false, facts), facts)
            }
            other.unless = steady(avoided(conditions, facts), facts)
            let then = node["then_stmt"]
            let otherwise = node["else_stmt"]
            if let then { value(then, &taken) }
            if let otherwise { value(otherwise, &other) }
            let thenLeaves = then.map(leaves) == true
            let elseLeaves = otherwise.map(leaves) == true
            if thenLeaves, !elseLeaves {
                other.unless = facts.unless
                facts = other
            } else if elseLeaves, !thenLeaves {
                taken.unless = facts.unless
                facts = taken
            }
        }

        mutating func guarded(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            let conditions = node.all("conditions")
            var taken = facts
            for element in conditions { condition(element, &taken) }
            var other = facts
            untaken(conditions, &other)
            other.unless = steady(avoided(conditions, facts), facts)
            if let body = node["body"] { value(body, &other) }
            facts = taken
        }

        private func avoided(_ conditions: [Fleet.Trap.Node], _ facts: Fleet.Trap.Facts) -> Swift.Set<Fleet.Trap.Relation>? {
            var inside = facts
            var all: Swift.Set<Fleet.Trap.Relation> = []
            for condition in conditions {
                guard condition.kind == "pattern" else {
                    guard let known = relations(condition, true, inside) else { return nil }
                    all.formUnion(known)
                    continue
                }
                guard let initial = condition["initializer"], let known = present(initial, inside) else { return nil }
                all.formUnion(known)
                if let name = condition["pattern"].flatMap(Self.bound), !changing.contains(name), let same = key(initial, inside) { inside.aliases[name] = same }
            }
            return all
        }

        private mutating func invariants(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> [(name: Swift.String, bound: Swift.String, above: Swift.Bool)] {
            let changes = changed(node)
            func steady(_ bound: Swift.String) -> Swift.Bool { !Self.moves(bound, with: changes) }
            var kept: [(name: Swift.String, bound: Swift.String, above: Swift.Bool)] = []
            for name in changes {
                for bound in bounds(named: name, facts) where steady(bound) { kept.append((name, bound, true)) }
                for bound in facts.beneath(name) where steady(bound) && !bound.contains("()") { kept.append((name, bound, false)) }
            }
            let count = Self.writes(node)
            while !kept.isEmpty {
                var trial = self
                trial.assigned = []
                var inside = facts
                trial.keep(&inside, across: node, changes)
                Self.hold(kept, &inside)
                trial.round(node, &inside)
                let written = Swift.Dictionary(grouping: trial.assigned, by: \.name)
                let holding = kept.filter { fact in
                    let assigned = written[fact.name] ?? []
                    return assigned.count == count[fact.name] && assigned.allSatisfy { (fact.above ? $0.atMost : $0.atLeast).contains(fact.bound) }
                }
                if holding.count == kept.count { return kept }
                kept = holding
            }
            return []
        }

        private func returning(_ nodes: [Fleet.Trap.Node]) -> Swift.Set<Swift.String> {
            nodes.reduce(into: []) { changes, node in
                guard ["brace_stmt", "if_stmt", "guard_stmt"].contains(node.kind) else { return changes.formUnion(changed(node)) }
                guard node.kind == "brace_stmt", let last = node.all("elements").last, Self.ends(last) else { return changes.formUnion(returning(node.children)) }
                let elements = node.all("elements")
                changes.formUnion(returning(elements.lastIndex(where: Self.continues).map { Swift.Array(elements[...$0]) } ?? []))
            }
        }

        private static func ends(_ node: Fleet.Trap.Node) -> Swift.Bool {
            node.kind == "return_stmt" || node.kind == "break_stmt" && node.start == node.end
        }

        private static func continues(_ node: Fleet.Trap.Node) -> Swift.Bool {
            node.kind == "continue_stmt" || node.children.contains(where: continues)
        }

        private static func moves(_ bound: Swift.String, with changes: Swift.Set<Swift.String>) -> Swift.Bool {
            changes.contains { bound == $0 || ["\($0).", "\($0)+", "\($0)-"].contains(where: bound.hasPrefix) }
        }

        private static func hold(_ kept: [(name: Swift.String, bound: Swift.String, above: Swift.Bool)], _ facts: inout Fleet.Trap.Facts) {
            for fact in kept {
                if fact.above { facts.set(fact.name, atMost: fact.bound) } else { facts.set(fact.bound, atMost: fact.name) }
            }
        }

        private func bounds(named name: Swift.String, _ facts: Fleet.Trap.Facts) -> Swift.Set<Swift.String> {
            facts.above(name).filter { $0 != name && $0.hasSuffix(".endIndex") }
        }

        private static func writes(_ node: Fleet.Trap.Node) -> [Swift.String: Swift.Int] {
            var count: [Swift.String: Swift.Int] = [:]
            func visit(_ node: Fleet.Trap.Node) {
                if node.kind == "assign_expr" || node.kind == "inout_expr", let target = node["dest"] ?? node["sub_expr"] {
                    let bare = Self.bare(target)
                    if bare.kind == "declref_expr", let name = bare.reference?.name { count[name, default: 0] &+= 1 }
                }
                for child in node.children { visit(child) }
            }
            visit(node)
            return count
        }

        mutating func loop(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            depth += 1
            defer { depth -= 1 }
            let kept = invariants(node, facts)
            let lows = changed(node).filter { rises($0, in: node) }.flatMap { name in
                facts.atMost.filter { $0.key.hasSuffix(".startIndex") && $0.value.contains(name) }.map { (low: $0.key, name: name) }
            }
            let sums = sums(node, facts) { $0.round(node, &$1) }
            keep(&facts, across: node, changed(node))
            facts.numbers.merge(sums) { $1 }
            Self.hold(kept, &facts)
            for fact in lows where facts.untouched(fact.low) { facts.set(fact.low, atMost: fact.name) }
            round(node, &facts)
        }

        private func rises(_ name: Swift.String, in node: Fleet.Trap.Node) -> Swift.Bool {
            func written(_ node: Fleet.Trap.Node?) -> Swift.Bool { node.flatMap { key($0, .init(), plain: true) } == name }
            func step(_ node: Fleet.Trap.Node) -> Swift.Bool {
                let bare = Self.bare(node)
                return Self.callee(bare)?.reference?.name == "index" && Self.labels(bare) == ["after"] && written(Self.arguments(bare).first)
            }
            if node.kind == "call_expr", Self.callee(node)?.reference?.name == "formIndex", Self.labels(node) == ["after"], written(Self.arguments(node).first?["sub_expr"]) {
                return true
            }
            if node.kind == "assign_expr", written(node["dest"]) { return node["src"].map(step) == true }
            if node.kind == "inout_expr", written(node["sub_expr"]) { return false }
            return node.children.allSatisfy { rises(name, in: $0) }
        }

        private mutating func round(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            var inside = facts
            let conditions = node.all("conditions") + node.all("cond")
            if node.kind == "while_stmt" {
                for element in conditions { condition(element, &inside) }
            }
            if let body = node["body"] { value(body, &inside) }
            if node.kind == "repeat_while_stmt" {
                for element in conditions { value(element, &inside) }
            }
        }

        mutating func iterate(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            guard let sequence = node["parsed_sequence"], let pattern = node["pattern"] else { return keep(&facts, across: node, changed(node)) }
            value(sequence, &facts)
            traverse(node, sequence, facts)
            depth += 1
            defer { depth -= 1 }
            let sums = sums(node, facts) { $0.pass(node, sequence, pattern, [], $1) }
            let walk = walk(node, sequence, facts)
            keep(&facts, across: node, changed(node))
            facts.numbers.merge(sums) { $1 }
            let before = facts
            if let end = walk?.end { for name in walk?.counters ?? [] { facts.set(name, atMost: end) } }
            pass(node, sequence, pattern, walk?.counters ?? [], before)
        }

        private func walk(
            _ node: Fleet.Trap.Node,
            _ sequence: Fleet.Trap.Node,
            _ facts: Fleet.Trap.Facts
        ) -> (counters: Swift.Set<Swift.String>, end: Swift.String?)? {
            let bare = Self.bare(sequence)
            let bounds = Self.arguments(bare)
            var low: Swift.Int128 = 0
            var end: Swift.String?
            if let callee = Self.callee(bare)?.reference, Fleet.Trap.Standard.declares(callee.usr), ["..<", "..."].contains(callee.name), bounds.count == 2 {
                guard let first = interval(bounds[0], facts) else { return nil }
                low = first.low
                end = callee.name == "..<" ? key(bounds[1], facts) : nil
            } else {
                let indices = bare.kind == "member_ref_expr" && bare.reference?.name == "indices" ? bare["base"] : nil
                let whole = Self.callee(bare)?.reference?.name == "enumerated" ? Self.receiver(bare) : indices
                guard let whole, whole.type.hasPrefix("$sSa") else { return nil }
                end = key(whole, facts).map { "\($0).count" }
            }
            let changes = changed(node)
            if let known = end, Swift.Int128(known) != nil || Self.moves(known, with: changes) { end = nil }
            let counters = changes.filter { name in !captured.contains(name) && facts.ranges[name].map { $0.high <= low } == true && Self.rises(name, once: node) }
            return (counters, end)
        }

        private static func rises(_ name: Swift.String, once node: Fleet.Trap.Node) -> Swift.Bool {
            func steps(_ node: Fleet.Trap.Node) -> Swift.Int {
                guard !["while_stmt", "repeat_while_stmt", "for_each_stmt"].contains(node.kind) else { return 0 }
                let arguments = arguments(node)
                let isStep =
                    node.kind == "binary_expr" && callee(node)?.reference?.name == "+=" && arguments.last.flatMap(literal) == .exactly(1)
                    && arguments.first.map(bare)?.reference?.name == name && arguments.first.flatMap { Fleet.Trap.Interval.of(type: $0.type) } != nil
                return node.children.reduce(isStep ? 1 : 0) { $0 &+ steps($1) }
            }
            return writes(node)[name] == 1 && node["body"].map(steps) == 1
        }

        private mutating func pass(
            _ node: Fleet.Trap.Node,
            _ sequence: Fleet.Trap.Node,
            _ pattern: Fleet.Trap.Node,
            _ counters: Swift.Set<Swift.String>,
            _ facts: Fleet.Trap.Facts
        ) {
            var inside = facts
            let changes = returning(node.children)
            let bare = Self.bare(sequence)
            inside.path = open(sequence, facts).flatMap { roots in facts.path.map { $0.union(roots) } }
            inside.shadow(Self.names(pattern))
            if let source = source(sequence, facts), Self.sized(sequence.type), let name = Self.bound(pattern) { inside.open[name] = source.root }
            let sign = Self.callee(bare)?.reference?.name
            if let name = Self.bound(pattern) {
                inside.forget([name], fresh: true)
                if !step(name, through: sequence, changing: changes, &inside), let element = Fleet.Trap.Interval.of(type: pattern.type) { inside.ranges[name] = element }
                for counter in counters where !changing.contains(name) { inside.set(counter, atMost: name) }
            } else if pattern.kind == "pattern_tuple", sign == "zip", (Self.callee(bare)?.reference?.usr).map(Fleet.Trap.Standard.declares) == true {
                for (element, part) in zip(pattern.all("elements"), Self.arguments(bare)) {
                    guard let name = Self.bound(element["pattern"] ?? element) else { continue }
                    inside.forget([name], fresh: true)
                    _ = step(name, through: part, changing: changes, &inside)
                }
            } else if pattern.kind == "pattern_tuple", sign == "enumerated", let first = pattern.all("elements").first,
                let name = Self.bound(first["pattern"] ?? first)
            {
                inside.forget([name])
                inside.ranges[name] = .count
                if let base = Self.receiver(bare), base.type.hasPrefix("$sSa"),
                    let collection = key(base, inside), !Self.moves(collection, with: changes)
                {
                    inside.set(name, below: "\(collection).count")
                }
                for counter in counters where !changing.contains(name) { inside.set(counter, atMost: name) }
            }
            if let filter = node["where"] {
                value(filter, &inside)
                learn(filter, true, &inside)
                narrow(filter, true, &inside)
                inside.path = nil
            }
            if let body = node["body"] { value(body, &inside) }
        }

        func step(
            _ name: Swift.String,
            through sequence: Fleet.Trap.Node,
            changing changes: Swift.Set<Swift.String> = [],
            _ facts: inout Fleet.Trap.Facts
        ) -> Swift.Bool {
            let bare = Self.whole(sequence)
            if let sign = Self.callee(bare)?.reference?.name, sign == "..<" || sign == "..." {
                span(bare, name, &facts)
                facts.below[name] = facts.below[name]?.filter { !Self.moves($0, with: changes) }
                facts.atMost[name] = facts.atMost[name]?.filter { !Self.moves($0, with: changes) }
                return true
            }
            guard bare.kind == "member_ref_expr", let member = bare.reference, member.name == "indices",
                Self.bare(sequence).kind == "member_ref_expr" || Fleet.Trap.Standard.declares(member.usr), let base = bare["base"], let collection = key(base, facts)
            else { return false }
            facts.ranges[name] = .count
            if let size = Self.fixed(base.type) { facts.set(name, below: size) }
            guard !Self.moves(collection, with: changes) else { return true }
            facts.set(name, below: "\(collection).count")
            facts.set(name, below: "\(collection).endIndex")
            raise("\(collection).count", to: 1, &facts)
            return true
        }

        private static func whole(_ sequence: Fleet.Trap.Node) -> Fleet.Trap.Node {
            let bare = bare(sequence)
            guard let callee = callee(bare)?.reference, ["reversed", "dropFirst", "dropLast", "prefix", "suffix"].contains(callee.name), Fleet.Trap.Standard.declares(callee.usr),
                let inner = receiver(bare)
            else { return bare }
            return whole(inner)
        }

        func span(_ range: Fleet.Trap.Node, _ name: Swift.String, _ facts: inout Fleet.Trap.Facts) {
            let bounds = Self.arguments(range)
            guard bounds.count == 2, let sign = Self.callee(range)?.reference?.name, sign == "..<" || sign == "..." else { return }
            if let low = interval(bounds[0], facts), let high = interval(bounds[1], facts) {
                facts.ranges[name] = .init(low.low, Swift.max(low.low, sign == "..<" ? Fleet.Trap.Interval.sum(high.high, -1) : high.high))
            }
            guard let upper = key(bounds[1], facts) else { return }
            if sign == "..<" {
                facts.set(name, below: upper)
            } else {
                facts.set(name, atMost: upper)
                if upper.hasSuffix("-1") { facts.set(name, below: Swift.String(upper.dropLast(2))) }
            }
        }

        mutating func choose(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            var subject: Swift.String?
            if let expression = node["subject_expr"] {
                value(expression, &facts)
                subject = key(expression, facts)
            }
            for item in node.all("cases") {
                var inside = facts
                let labels = item.all("case_label_items")
                match(node["subject_expr"], labels, &inside)
                if let subject, let known = matched(labels, facts) { inside.ranges[subject] = known }
                for label in labels {
                    guard let filter = label["where_expr"] else { continue }
                    var tried = inside
                    value(filter, &tried)
                    if labels.count == 1 { learn(filter, true, &inside) }
                    narrow(filter, labels.count == 1 ? true : nil, &inside)
                    inside.path = nil
                }
                if let body = item["body"] { value(body, &inside) }
            }
        }

        private func matched(_ labels: [Fleet.Trap.Node], _ facts: Fleet.Trap.Facts) -> Fleet.Trap.Interval? {
            var whole: Fleet.Trap.Interval?
            for label in labels {
                guard let match = label["pattern"]?["match_expr"], let given = Self.arguments(match).first, let one = spanned(given, facts) else { return nil }
                whole = whole.map(one.joined) ?? one
            }
            return whole
        }

        private func spanned(_ pattern: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Fleet.Trap.Interval? {
            let bare = Self.bare(pattern)
            let ends = Self.arguments(bare)
            guard let sign = Self.callee(bare)?.reference, sign.name == "..." || sign.name == "..<", Fleet.Trap.Standard.declares(sign.usr), ends.count == 2 else {
                return Self.literal(bare)
            }
            guard Fleet.Trap.Interval.of(type: ends[0].type) != nil, let low = interval(ends[0], facts), let high = interval(ends[1], facts) else { return nil }
            let last = sign.name == "..." ? high.high : Fleet.Trap.Interval.sum(high.high, -1)
            return low.low <= last ? .init(low.low, last) : nil
        }

        mutating func ternary(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) -> Fleet.Trap.Interval? {
            guard let test = node["cond_expr"], let then = node["then_expr"], let other = node["else_expr"] else { return nil }
            value(test, &facts)
            var taken = facts
            learn(test, true, &taken)
            narrow(test, true, &taken)
            enter(test, true, from: facts, &taken)
            var untaken = facts
            learn(test, false, &untaken)
            narrow(test, false, &untaken)
            enter(test, false, from: facts, &untaken)
            let first = values(then, &taken)
            let second = values(other, &untaken)
            guard let first, let second else { return nil }
            return first.joined(second)
        }

        mutating func closure(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts, _ parameters: [Swift.String]) {
            var inside = facts
            inside.forget(changing)
            if node.kind == "closure_expr", !once { inside.fresh = [] }
            inside.forget(Swift.Set(parameters).subtracting(spanned), fresh: true)
            spanned = []
            inside.shadow(.init(parameters))
            start(parameters, &inside)
            depth += 1
            defer { depth -= 1 }
            if node.kind != "autoclosure_expr" { inside.path = nil }
            nested += 1
            defer { nested -= 1 }
            once = false
            if let body = node["body"] ?? node["single_expr_body"] ?? (node.kind == "brace_stmt" ? node : nil) { value(body, &inside) }
        }

        mutating func bind(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            for entry in node.all("pattern_entries") {
                guard let pattern = entry["pattern"] else { continue }
                let initial = entry["processed_init"] ?? entry["original_init"]
                let values = initial.flatMap { self.values($0, &facts) }
                guard let name = Self.bound(pattern) else {
                    facts.shadow(Self.names(pattern))
                    if let initial { split(pattern, initial, &facts) }
                    continue
                }
                let known = initial.map { bounds(of: $0, facts) }
                let start = initial.flatMap { preceding($0, facts)?.start }
                let number = initial.flatMap { fraction($0, facts) }
                let whole = initial.flatMap { floored($0, facts) }
                let lows = initial.map { greater($0, facts) } ?? []
                let edge = initial.map(Self.bare).flatMap { $0.kind == "member_ref_expr" ? $0.reference?.name : nil }.map { $0 == "startIndex" || $0 == "endIndex" } == true
                let soon = initial.map { self.soon($0, facts) } == true
                let same = initial.flatMap { edge || index.numeric($0.type) || Self.abstract($0.type) ? key($0, facts) : nil }
                facts.forget([name], fresh: true)
                facts.shadow([name])
                if let initial, !changing.contains(name), Self.plain(initial), !Fleet.Trap.Facts.uses(initial, name) { facts.made[name] = initial }
                if let values { facts.ranges[name] = values }
                if let number { facts.numbers[name] = number }
                if let whole, whole != name, !changing.contains(name) { facts.floors[name] = whole }
                guard let initial else { continue }
                for low in lows where low != name && !low.hasPrefix("\(name).") && !low.hasPrefix("\(name)+") && !low.hasPrefix("\(name)-") { facts.set(low, atMost: name) }
                if soon, !changing.contains(name) { facts.near.insert(name) }
                if let known { take(known, for: name, &facts) }
                if let start, !start.hasPrefix("\(name).") { facts.set(start, atMost: name) }
                if let same, Swift.Int128(same) == nil, same != name, !same.hasPrefix("\(name)."), !same.contains("+"), !same.contains("-") {
                    facts.set(name, atMost: same)
                    facts.set(same, atMost: name)
                }
                if !changing.contains(name) { found(name, in: initial, &facts) }
                let bare = Self.bare(initial)
                if Self.callee(bare)?.reference?.name == "%", let values, values.low >= 0, let divisor = Self.arguments(bare).last,
                    let spelled = key(divisor, facts)
                {
                    facts.set(name, below: spelled)
                }
                if bare.kind == "array_expr" {
                    let count = bare.all("elements").count
                    facts.ranges["\(name).count"] = .exactly(Swift.Int128(count))
                }
                if bare.kind == "member_ref_expr", bare.reference?.name == "count", let spelled = key(bare, facts),
                    !changing.contains(name)
                {
                    facts.aliases[name] = spelled
                    facts.ranges[spelled] = facts.ranges[spelled] ?? .count
                }
            }
        }

        private func risen(_ name: Swift.String, _ source: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Set<Swift.String> {
            let bare = Self.bare(source)
            guard Self.callee(bare)?.reference?.name == "index", Self.labels(bare) == ["after"], (Self.callee(bare)?.reference?.usr).map(Fleet.Trap.Standard.declares) == true,
                Self.arguments(bare).first.flatMap({ key($0, facts) }) == name
            else { return [] }
            return facts.beneath(name)
        }

        private func take(
            _ known: (below: Swift.Set<Swift.String>, atMost: Swift.Set<Swift.String>),
            for name: Swift.String,
            _ facts: inout Fleet.Trap.Facts
        ) {
            func apart(_ bound: Swift.String) -> Swift.Bool { bound != name && !bound.hasPrefix("\(name).") && !bound.hasPrefix("\(name)+") }
            for bound in known.below where apart(bound) { facts.set(name, below: bound) }
            for bound in known.atMost where apart(bound) { facts.set(name, atMost: bound) }
        }

        mutating func assign(_ node: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            guard let source = node["src"], let target = node["dest"] else { return }
            let untested = facts
            let values = values(source, &facts)
            store(target, values)
            if nested == 0, Self.isSelf(target) || making && (Self.bare(target).reference?.usr).map(index.sole.contains) == true { conclude(source, facts, from: untested) }
            let before = found.count
            storing = true
            stored = source
            value(target, &facts)
            storing = false
            stored = nil
            found = Swift.Array(found.prefix(before)) + found.dropFirst(before).filter { $0.kind != .unowned || $0.start != target.start }
            guard let name = key(target, facts) else { return }
            let known = bounds(of: source, facts)
            let plain = Self.bare(source).kind == "declref_expr" ? key(source, facts) : nil
            let start = preceding(source, facts)?.start
            let lows = (plain.map { facts.beneath($0).union([$0]) } ?? start.map { [$0] } ?? risen(name, source, facts)).union(greater(source, facts))
            let number = fraction(source, facts)
            let gone = changed(node)
            facts.forget(gone)
            sum(name, number, &facts)
            take(known, for: name, &facts)
            if Self.bare(target).kind == "declref_expr" {
                let kept = lows.filter { Swift.Int128($0) == nil && !Self.moves($0, with: gone) }
                for low in kept { facts.set(low, atMost: name) }
                assigned.append((name, known.atMost.union(known.below), kept))
            }
            if ["declref_expr", "member_ref_expr"].contains(Self.bare(target).kind), let values { facts.ranges[name] = values }
            kept(node, target, source, facts)
        }
    }
#endif
