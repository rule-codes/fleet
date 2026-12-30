#if Command
    import Fleet

    extension Fleet.Coverage.Uncounted {
        struct Span: Sendable {
            let start: Fleet.Coverage.Position
            let end: Fleet.Coverage.Position
        }
    }

    extension Fleet.Coverage.Uncounted.Span {
        func contains(_ position: Fleet.Coverage.Position) -> Swift.Bool { start <= position && position < end }
    }
#endif
