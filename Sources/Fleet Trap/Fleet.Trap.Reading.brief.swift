#if Command
    internal import Fleet

    extension Fleet.Trap.Reading {
        private static var brief: Fleet.Trap.Interval { .init(Fleet.Trap.Interval.opposite(second << 32), second << 32) }

        private static var second: Swift.Int128 { 1_000_000_000_000_000_000 }

        func awaits(_ arguments: [Fleet.Trap.Node], _ labels: [Swift.String], _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            guard labels.first == "for" || labels.first == "until" else { return false }
            return zip(arguments, labels).allSatisfy { argument, label in
                if argument.kind == "default_argument_expr" { return true }
                return switch label {
                case "for": brief(argument, facts)
                case "until": soon(argument, facts)
                case "tolerance": Self.bare(argument).kind == "nil_literal_expr" || brief(argument, facts)
                case "clock": true
                default: false
                }
            }
        }

        static var elapsed: Fleet.Trap.Interval { brief }

        static func isInstant(_ type: Swift.String) -> Swift.Bool {
            type == "$s12_Concurrency15ContinuousClockV7InstantVD" || type == "$s12_Concurrency15SuspendingClockV7InstantVD"
                || type == "$ss15ContinuousClockV7InstantVD" || type == "$ss15SuspendingClockV7InstantVD"
        }

        static func isNow(_ node: Fleet.Trap.Node) -> Swift.Bool {
            let bare = bare(node)
            guard isInstant(bare.type), bare.kind == "member_ref_expr" || bare.kind == "declref_expr", let reference = bare.reference else { return false }
            return reference.name == "now" && Fleet.Trap.Standard.declares(reference.usr)
        }

        func between(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            let bare = Self.bare(node)
            guard bare.type == "$ss8DurationVD", let callee = Self.callee(bare)?.reference, Fleet.Trap.Standard.declares(callee.usr) else { return false }
            let arguments = Self.arguments(bare)
            if callee.name == "duration", Self.labels(bare) == ["to"], arguments.count == 1, let receiver = Self.receiver(bare) {
                return moment(receiver, facts) && moment(arguments[0], facts)
            }
            return callee.name == "-" && arguments.count == 2 && moment(arguments[0], facts) && moment(arguments[1], facts)
        }

        private func moment(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            let bare = Self.bare(node)
            guard Self.isInstant(bare.type) else { return false }
            return soon(bare, facts) || bare.reference.map { index.moments.contains($0.usr) } == true
        }

        private func brief(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            let bare = Self.bare(node)
            return bare.type == "$ss8DurationVD" && interval(bare, facts)?.within(Self.brief) == true
        }

        func soon(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            let bare = Self.bare(node)
            if let reference = bare.reference, bare.kind == "member_ref_expr" || bare.kind == "declref_expr" {
                if reference.name == "now", Fleet.Trap.Standard.declares(reference.usr) { return true }
                return bare.kind == "declref_expr" && facts.near.contains(reference.name)
            }
            guard let callee = Self.callee(bare)?.reference, Fleet.Trap.Standard.declares(callee.usr) else { return false }
            let arguments = Self.arguments(bare)
            if callee.name == "advanced", Self.labels(bare) == ["by"] { return Self.receiver(bare).map { soon($0, facts) } == true && arguments.allSatisfy { brief($0, facts) } }
            return callee.name == "+" && arguments.count == 2 && soon(arguments[0], facts) && brief(arguments[1], facts)
        }

        mutating func components(_ node: Fleet.Trap.Node, _ base: Fleet.Trap.Node, _ facts: inout Fleet.Trap.Facts) {
            let whole = Fleet.Trap.Interval(Self.second * Swift.Int128(Swift.Int64.min), Self.second * (Swift.Int128(Swift.Int64.max) + 1) - 1)
            guard interval(base, facts)?.within(whole) != true else { return }
            let place = key(base, facts)
            let needs: Swift.Set<Fleet.Trap.Relation>? = place.map { [.from($0, whole.low), .upTo($0, whole.high)] }
            if let needs, needs.allSatisfy(facts.proves) { return }
            add(
                .conversion,
                node,
                "the seconds may not fit",
                shown: reach(base, facts).flatMap { $0.leaves(whole) ? $0.roots : nil },
                needs: steady(needs, facts)
            )
            for relation in needs ?? [] { facts.take(relation) }
        }
    }
#endif
