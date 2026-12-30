#if Command
    internal import JSON
    internal import Fleet

    extension Fleet.Sweep {
        static func count(_ value: JSON) -> Swift.Int { Swift.Int(value) ?? 0 }
    }
#endif
