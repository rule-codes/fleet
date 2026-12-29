#if Command
    import Fleet

    extension Fleet.Application.Sweep.Heads {
        package struct Entry: Sendable, Equatable {
            package let name: Swift.String
            package let owner: Swift.String
            package let sha: Swift.String
            package let description: Swift.String
            package let main: Swift.String?

            package init(name: Swift.String, owner: Swift.String, sha: Swift.String, description: Swift.String = "", main: Swift.String? = nil) {
                self.name = name
                self.owner = owner
                self.sha = sha
                self.description = description
                self.main = main
            }
        }
    }
#endif
