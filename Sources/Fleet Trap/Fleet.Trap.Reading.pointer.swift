#if Command
    internal import Fleet

    extension Fleet.Trap.Reading {
        private static func pointer(_ type: Swift.String) -> Swift.Bool {
            ["$sSp", "$sSP", "$sSV", "$sSv"].contains { type.hasPrefix($0) }
        }

        mutating func pointer(
            _ node: Fleet.Trap.Node,
            _ name: Swift.String,
            _ arguments: [Fleet.Trap.Node],
            _ labels: [Swift.String],
            _ values: [Fleet.Trap.Interval?],
            _ receiver: Fleet.Trap.Node?,
            _ facts: Fleet.Trap.Facts
        ) -> Fleet.Trap.Interval?? {
            if let scale = Self.scale(node), let length = arguments.first { return scaled(node, length, by: scale, facts) }
            if name == "unsafeBitCast", arguments.count == 2 {
                let words = ["$sSu", "$sSi", "$sScJ"]
                return words.contains { "\($0)D" == arguments[0].type } && words.contains { "\($0)mD" == arguments[1].type } ? .some(nil) : nil
            }
            if name == "index", labels == ["after"] || labels == ["before"], receiver.map({ $0.type.hasPrefix("$sSay") }) == true, let first = values.first.flatMap(\.self),
                let position = arguments.first, let whole = Fleet.Trap.Interval.of(type: "$sSiD")
            {
                let after = labels == ["after"]
                if after ? first.high < whole.high : first.low > whole.low { return .some(nil) }
                let reach = reach(position, facts)
                let shown = after ? reach?.high == whole.high : reach?.low == whole.low
                add(.arithmetic, node, "the result may not fit", shown: shown ? reach?.roots : nil)
                return .some(nil)
            }
            if name == "append", let receiver, ["$ss10OutputSpanV", "$ss13OutputRawSpanV"].contains(where: { receiver.type.hasPrefix($0) }) {
                let room = key(receiver, facts).map { "\($0).freeCapacity" }
                let one = labels == [""] && room.flatMap { facts.ranges[$0] }.map { $0.low >= 1 } == true
                let many = labels == ["repeating", "count"] && room.flatMap { room in arguments.last.map { fits($0, in: room, facts) } } == true
                if !one, !many { add(.precondition, node, "the span may be full", shown: open(receiver, facts)) }
            }
            if name == "allocate", labels == ["capacity"], let count = values.first.flatMap(\.self), let capacity = arguments.first {
                if count.low >= 0, count.high <= Fleet.Trap.Reach.many { return .some(nil) }
                add(.precondition, node, "the count may be negative or too large", shown: outside(capacity, facts))
                return .some(nil)
            }
            guard let receiver, Self.pointer(receiver.type) else { return nil }
            if ["successor", "predecessor", "move", "storeBytes", "advanced"].contains(name), name != "storeBytes" { return .some(nil) }
            if name == "initialize", labels == ["to"] { return .some(nil) }
            guard let (_, (argument, value)) = zip(labels, zip(arguments, values)).first(where: { $0.0 == "count" }) else { return nil }
            let counted = (name == "initialize" || name == "update") && labels == ["repeating", "count"] || name == "deinitialize" || name == "moveInitialize"
            if value.map({ $0.low >= 0 }) != true {
                add(.precondition, node, "the count may be negative", shown: negative(argument, facts))
                return .some(nil)
            }
            if counted { return .some(nil) }
            guard ["initialize", "update", "moveUpdate"].contains(name), labels.first == "from" else { return nil }
            add(.precondition, node, "the memory may overlap", shown: opened([receiver] + arguments.prefix(1), facts))
            return .some(nil)
        }

        static func scale(_ node: Fleet.Trap.Node) -> Swift.Int128? {
            let scales: [Swift.String: Swift.Int128] = [
                "seconds": 1_000_000_000_000_000_000, "milliseconds": 1_000_000_000_000_000, "microseconds": 1_000_000_000_000, "nanoseconds": 1_000_000_000,
            ]
            guard node.type == "$ss8DurationVD", arguments(node).count == 1, let callee = callee(node)?.reference, Fleet.Trap.Standard.declares(callee.usr) else { return nil }
            return scales[callee.name]
        }

        static func fixed(_ node: Fleet.Trap.Node) -> Fleet.Trap.Interval? {
            if let literal = literal(node) { return literal }
            let bare = bare(node)
            let arguments = arguments(bare)
            if let scale = scale(bare) { return arguments.first.flatMap(fixed)?.applying("*", .exactly(scale)) }
            guard arguments.count == 2, let sign = callee(bare)?.reference, Fleet.Trap.Standard.declares(sign.usr), ["+", "-", "*"].contains(sign.name),
                let left = arguments.first.flatMap(fixed), let right = arguments.last.flatMap(fixed)
            else { return nil }
            return left.applying(sign.name, right)
        }

        private mutating func scaled(
            _ node: Fleet.Trap.Node,
            _ argument: Fleet.Trap.Node,
            by scale: Swift.Int128,
            _ facts: Fleet.Trap.Facts
        ) -> Fleet.Trap.Interval?? {
            guard Fleet.Trap.Interval.of(type: argument.type) != nil else {
                add(.conversion, node, "the number may not fit, or be no number", shown: number(argument, facts))
                return .some(nil)
            }
            guard let value = interval(argument, facts), let range = value.applying("*", .exactly(scale)) else {
                add(.arithmetic, node, "the result may not fit", shown: reach(argument, facts).flatMap { $0.high == .max || $0.low == .min ? $0.roots : nil })
                return .some(nil)
            }
            return .some(range)
        }
    }
#endif
