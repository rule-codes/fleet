#if Command
    internal import Rule

    extension Rule.Conformance {
        struct Span: Hashable {
            let start: Swift.Int
            let end: Swift.Int
        }
    }
#endif
