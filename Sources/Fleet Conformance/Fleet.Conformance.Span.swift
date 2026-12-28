#if Command
    internal import Fleet

    extension Fleet.Conformance {
        struct Span: Hashable {
            let start: Swift.Int
            let end: Swift.Int
        }
    }
#endif
