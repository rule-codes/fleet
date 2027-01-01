#if Command
    package import Fleet
    package import Sweep

    extension Sweep::Sweep.List.Entry {
        package var slug: Fleet.Repository.Slug {
            guard name.contains("/") else { return .init(owner: Fleet.organization, name: name) }
            return .init(owner: Swift.String(name.prefix { $0 != "/" }), name: Swift.String(name.drop { $0 != "/" }.dropFirst()))
        }
    }
#endif
