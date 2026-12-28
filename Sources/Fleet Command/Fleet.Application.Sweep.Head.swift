#if Command
    import Git
    import Fleet

    extension Fleet.Application.Sweep {
        struct Head: Sendable, Equatable {
            let sha: Swift.String
            let owner: Swift.String
            let former: [Swift.String]
            let isUnreadable: Swift.Bool

            init(sha: Swift.String, owner: Swift.String = Fleet.organization, former: [Swift.String] = [], isUnreadable: Swift.Bool = false) {
                self.sha = sha
                self.owner = owner
                self.former = former
                self.isUnreadable = isUnreadable
            }
        }
    }

    extension Fleet.Application.Sweep.Head {
        func commit(of name: Swift.String) throws(Fleet::Fleet.Error) -> Git.Object.ID {
            guard let commit = Git.Object.ID(rawValue: sha) else { throw .configuration("heads.json gives no commit of \(name)") }
            return commit
        }
    }
#endif
