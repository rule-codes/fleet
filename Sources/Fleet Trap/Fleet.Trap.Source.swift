#if Command
    internal import Fleet

    extension Fleet.Trap {
        struct Source {
            let tree: Node
            let parameters: [Node]
            let making: Swift.Bool
            let hidden: Swift.Bool
            let state: Swift.Set<Relation>
            let own: Swift.String?
            let fractions: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Trap.Source {
        static func own(_ node: Fleet.Trap.Node) -> Swift.String? {
            if node.kind == "declref_expr", node.reference?.name == "self", Fleet.Trap.Reading.generic(node.type) { return Fleet.Trap.Handed.unmarked(node.type) }
            for child in node.children {
                if let own = own(child) { return own }
            }
            return nil
        }
    }
#endif
