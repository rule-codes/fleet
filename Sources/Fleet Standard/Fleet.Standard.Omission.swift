#if Command
    internal import Product_Macro
    package import Fleet

    extension Fleet.Standard {
        @Memberwise
        package struct Omission: Hashable {
            package let clauses: [Clause.ID]
            package let reason: Swift.String
            @Default("")
            package let detail: Swift.String
            @Default([])
            package let words: [Swift.String]
        }
    }

    extension Fleet.Standard.Omission {
        package static let onPurpose: Swift.String = "on purpose"

        package var known: Fleet.Standard.Reason? { .init(rawValue: reason) }

        package var isExplained: Swift.Bool {
            switch known {
            case .later: issue != nil
            case .obsolete, .elsewhere, .advice: detail.contains { !$0.isWhitespace }
            case nil: false
            }
        }

        package var issue: Swift.String? {
            guard known == .later else { return nil }
            return Fleet.Standard.Text.match(Swift.Substring(detail), /[\w.\-]+\/[\w.\-]+#[1-9]\d*/) == nil ? nil : detail
        }
    }
#endif
