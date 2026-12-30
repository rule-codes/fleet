#if Command
    internal import Fleet

    extension Fleet.Trap.Reading {
        private static func counting(_ name: Swift.String, _ receiver: Fleet.Trap.Node?) -> Swift.Bool {
            guard name == "withUnsafeMutableBufferPointer" || name == "withUnsafeMutableBytes", let receiver else { return false }
            return ["$ss10OutputSpanV", "$ss13OutputRawSpanV"].contains { receiver.type.hasPrefix($0) }
        }

        private static func lending(_ name: Swift.String, _ receiver: Fleet.Trap.Node?) -> Swift.Bool {
            guard let receiver else { return false }
            if name == "withContiguousMutableStorageIfAvailable" { return true }
            return name == "withUnsafeMutableBufferPointer" && ["$sSay", "$ss10ArraySliceV", "$ss15ContiguousArrayV"].contains { receiver.type.hasPrefix($0) }
        }

        mutating func lend(
            _ node: Fleet.Trap.Node,
            _ name: Swift.String,
            _ argument: Fleet.Trap.Node,
            _ receiver: Fleet.Trap.Node?,
            _ labels: [Swift.String],
            _ facts: Fleet.Trap.Facts
        ) {
            if name == "init", labels == ["initializingWith"], node.type.hasPrefix("$ss11InlineArrayV") {
                add(.precondition, node, "the closure may leave a part of the array without a value", shown: handed(argument, facts))
                return
            }
            let counts = Self.counting(name, receiver)
            guard counts || Self.lending(name, receiver), Self.bare(argument).kind != "closure_expr" else { return }
            let reason = counts ? "the library checks the count the closure leaves" : "the library checks that the closure keeps the buffer"
            add(.precondition, node, reason, shown: handed(argument, facts))
        }

        func start(_ parameters: [Swift.String], _ facts: inout Fleet.Trap.Facts) {
            for name in parameters {
                guard let lent = lent[name], case .count(let buffer) = lent.kind else { continue }
                facts.ranges[name] = .count
                if !buffer.isEmpty { facts.take(.most(name, "\(buffer).count")) }
            }
        }

        mutating func borrow(_ closure: Fleet.Trap.Node, _ name: Swift.String, _ receiver: Fleet.Trap.Node?) {
            let given = Fleet.Trap.Index.parameters(closure)
            let writes = written(closure)
            if Self.counting(name, receiver), given.count == 2 {
                lent[given[1]] = .init(kind: .count(of: given[0]), writes: writes[given[1], default: 0])
            } else if Self.lending(name, receiver), given.count == 1 {
                lent[given[0]] = .init(kind: .buffer, writes: writes[given[0], default: 0])
            }
        }

        mutating func kept(_ node: Fleet.Trap.Node, _ target: Fleet.Trap.Node, _ source: Fleet.Trap.Node?, _ facts: Fleet.Trap.Facts) {
            let bare = Self.bare(target)
            guard bare.kind == "declref_expr", let name = bare.reference?.name, let lent = lent[name] else { return }
            guard case .count(let buffer) = lent.kind else { return add(.precondition, node, lent.reason, shown: nil) }
            if let range = facts.span(name), range.low >= 0, range.high == 0 || !buffer.isEmpty && facts.isAtMost(name, "\(buffer).count") { return }
            let shown = source.flatMap { source in outside(source, facts) ?? (loosened(source, facts) ? [] : nil) }
            add(.precondition, node, lent.reason, shown: lent.writes == 1 ? shown : nil)
        }

        private func loosened(_ node: Fleet.Trap.Node, _ facts: Fleet.Trap.Facts) -> Swift.Bool {
            let bare = Self.bare(node)
            guard bare.kind == "declref_expr", let name = bare.reference?.name else { return false }
            return loose.contains(name) || facts.made[name].map { loosened($0, facts) } == true
        }

        mutating func pass(on node: Fleet.Trap.Node, _ function: Fleet.Trap.Node?, _ arguments: [Fleet.Trap.Node], _ facts: Fleet.Trap.Facts) {
            guard !lent.isEmpty, node.kind == "call_expr" else { return }
            for argument in arguments where argument.kind == "inout_expr" && !argument.implicit {
                let bare = Self.bare(argument)
                guard bare.kind == "declref_expr", let name = bare.reference?.name, let lent = lent[name] else { continue }
                add(.precondition, node, lent.reason, shown: lent.writes == 1 ? function.flatMap { handed($0, facts) } : nil)
            }
        }

        static func loosened(_ body: Fleet.Trap.Node, by parameters: Swift.Set<Swift.String>) -> Swift.Set<Swift.String> {
            var names: Swift.Set<Swift.String> = []
            func visit(_ node: Fleet.Trap.Node) {
                if node.kind == "call_expr", let function = node["fn"].map(bare), function.kind == "declref_expr", let name = function.reference?.name, parameters.contains(name) {
                    for argument in arguments(node) where argument.kind == "inout_expr" {
                        let bare = bare(argument)
                        if bare.kind == "declref_expr", let written = bare.reference?.name { names.insert(written) }
                    }
                }
                for child in node.children { visit(child) }
            }
            visit(body)
            return names
        }
    }
#endif
