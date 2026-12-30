#if Command
    import Git
    import Fleet
    import Product_Macro

    extension Fleet.Application.Sweep {
        @Memberwise
        struct Head: Sendable, Equatable {
            let sha: Swift.String
            @Default(Fleet.organization) let owner: Swift.String
            @Default([]) let former: [Swift.String]
            @Default(false) let isUnreadable: Swift.Bool
            @Default(nil) let main: Swift.String?
        }
    }

    extension Fleet.Application.Sweep.Head {
        var fork: Self? {
            guard owner == Fleet::Fleet.forks, let main, main != sha else { return nil }
            return .init(sha: main, owner: owner)
        }

        func commit(of name: Swift.String) throws(Fleet::Fleet.Error) -> Git.Object.ID {
            guard let commit = Git.Object.ID(rawValue: sha) else { throw .configuration("heads.json gives no commit of \(name)") }
            return commit
        }
    }
#endif
