#if Command
    internal import JSON
    internal import Fleet

    extension Fleet.Sweep {
        static func items(_ value: JSON) -> [JSON] { value.array ?? [] }
    }
#endif
