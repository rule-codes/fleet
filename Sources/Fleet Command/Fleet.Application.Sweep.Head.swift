#if Command
    import Git
    import Fleet

    extension Fleet.Application.Sweep {
        struct Head: Sendable, Equatable {
            let sha: Swift.String
            let owner: Swift.String
            let former: [Swift.String]
            let isUnreadable: Swift.Bool
            let main: Swift.String?

            init(
                sha: Swift.String,
                owner: Swift.String = Fleet.organization,
                former: [Swift.String] = [],
                isUnreadable: Swift.Bool = false,
                main: Swift.String? = nil
            ) {
                self.sha = sha
                self.owner = owner
                self.former = former
                self.isUnreadable = isUnreadable
                self.main = main
            }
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
