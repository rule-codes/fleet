#if Command
    package import Fleet

    extension Fleet.Reason {
        package enum Claim: Swift.String, Sendable, CaseIterable {
            case safe
            case precondition
            case lock
            case atomic
            case immutable
            case owned
            case confined
            case synchronized
            case runtime
            case upstream
            case caller
            case unnoticeable
            case unreachable
            case toolchain
            case uncounted
        }
    }

    extension Fleet.Reason.Claim {
        package var spelled: Swift.String { rawValue }

        package static let traps: Swift.Set<Self> = [.safe, .precondition]
        package static let breaks: Swift.Set<Self> = [.unnoticeable, .unreachable]
        package static let conformances: Swift.Set<Self> = [.toolchain]
        package static let allocations: Swift.Set<Self> = [.uncounted]
        package static let waivers = Swift.Set(allCases).subtracting(traps).subtracting(breaks).subtracting(conformances).subtracting(allocations)
    }
#endif
