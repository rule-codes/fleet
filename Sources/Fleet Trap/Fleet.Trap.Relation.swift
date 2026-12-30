#if Command
    internal import Fleet

    extension Fleet.Trap {
        enum Relation: Hashable {
            case below(Swift.String, Swift.String)
            case most(Swift.String, Swift.String)
            case apart(Swift.String, Swift.String)
            case from(Swift.String, Swift.Int128)
            case upTo(Swift.String, Swift.Int128)
        }
    }

    extension Fleet.Trap.Relation {
        var keys: [Swift.String] {
            switch self {
            case .below(let low, let high), .most(let low, let high), .apart(let low, let high): [low, high]
            case .from(let key, _), .upTo(let key, _): [key]
            }
        }

        func renamed(_ name: (Swift.String) -> Swift.String?) -> Self? {
            let names = keys.map { Fleet.Trap.Summary.renamed($0, name) }
            guard let first = names.first.flatMap(\.self), let last = names.last.flatMap(\.self) else { return nil }
            return switch self {
            case .below: .below(first, last)
            case .most: .most(first, last)
            case .apart: .apart(first, last)
            case .from(_, let bound): .from(first, bound)
            case .upTo(_, let bound): .upTo(first, bound)
            }
        }

        static func compared(_ sign: Swift.String, _ left: Swift.String, _ right: Swift.String) -> Swift.Set<Self>? {
            let first = Swift.Int128(left)
            let second = Swift.Int128(right)
            guard first == nil || second == nil else { return nil }
            func less(_ low: Swift.String, _ high: Swift.String, strict: Swift.Bool) -> Self {
                if let bound = Swift.Int128(high) { return .upTo(low, strict ? Fleet.Trap.Interval.sum(bound, -1) : bound) }
                if let bound = Swift.Int128(low) { return .from(high, strict ? Fleet.Trap.Interval.sum(bound, 1) : bound) }
                return strict ? .below(low, high) : .most(low, high)
            }
            switch sign {
            case "<": return [less(left, right, strict: true)]
            case "<=": return [less(left, right, strict: false)]
            case ">": return [less(right, left, strict: true)]
            case ">=": return [less(right, left, strict: false)]
            case "==": return [less(left, right, strict: false), less(right, left, strict: false)]
            case "!=": return first == nil && second == nil ? [.apart(left, right)] : nil
            default: return nil
            }
        }
    }
#endif
