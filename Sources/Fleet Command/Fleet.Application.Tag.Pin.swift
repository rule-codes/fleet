#if Command
    import Git
    import Product_Macro
    import Fleet
    import Fleet_Sweep
    import Sweep
    import Version

    extension Fleet.Application.Tag {
        @Memberwise
        struct Pin: Swift.Sendable, Swift.Equatable {
            var name: Swift.String
            var sha: Swift.String
            var role: Role = .row
            var version: Version.Semantic?
            var earlier: Version.Semantic?
        }
    }

    extension Fleet.Application.Tag.Pin {
        var entry: Sweep::Sweep.List.Entry {
            get throws(Fleet::Fleet.Error) {
                guard let commit = Git.Object.ID(rawValue: sha) else { throw .repository("\(sha) is not the commit of \(name)") }
                let listed: Sweep::Sweep.List.Role =
                    switch role {
                    case .row: .row
                    case .released: .released
                    case .outside: .outside
                    }
                return .init(name: name, commit: commit, role: listed, version: version)
            }
        }
    }
#endif
