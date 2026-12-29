#if Command
    import Fleet
    import Fleet_Compare
    import Fleet_Policy

    extension Fleet.Application.Version {
        static var revisions: [Swift.String: Swift.String] { revisions(in: Fleet::Fleet.Policy.current.identity.resolved) }

        static func revisions(in resolved: Swift.String) -> [Swift.String: Swift.String] {
            let pins: Fleet::Fleet.Compare.Pins
            do throws(Fleet::Fleet.Error) { pins = try .init(json: resolved) } catch { return [:] }
            return Swift.Dictionary(pins.pins.map { ($0.key.name, "\($0.value.revision)") }) { first, _ in first }
        }
    }
#endif
