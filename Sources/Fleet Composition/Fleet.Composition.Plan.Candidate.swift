#if Command
    internal import Git
    import JSON
    import Product_Macro
    import Fleet

    extension Fleet.Composition.Plan {
        struct Candidate {
            let node: Node
            let closure: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Composition.Plan.Candidate {
        var name: Swift.String { node.name }
    }
#endif
