#if Command
    package import Fleet
    package import Fleet_Standard

    extension Fleet.Readme {
        package static let notices: Swift.String = "NOTICE.md"

        package static func omitting(
            file text: Swift.String?,
            excludes: [Fleet.Inventory.Row.Exclusion],
            of document: Swift.String
        ) throws(Fleet.Error) -> Fleet.Standard? {
            if let text { return try Fleet.Standard(parsing: text) }
            let omissions = Fleet.Standard.omissions(excludes)
            return omissions.isEmpty ? nil : .init(document: document, omissions: omissions)
        }

        package static func lacking(in existing: Swift.String?, standard: Fleet.Standard?, noticed: Swift.Bool) -> [Kept] {
            Kept.allCases.filter { kept in
                let sourced =
                    switch kept {
                    case .start: false
                    case .leftOut: standard != nil
                    case .notice: noticed
                    }
                return !sourced && kept.section(in: existing) == nil
            }
        }
    }
#endif
