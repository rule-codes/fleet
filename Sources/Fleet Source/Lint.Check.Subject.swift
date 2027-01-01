#if Command
    package import Fleet
    import Lint_Check

    extension Lint.Check.Subject {
        package var repository: Fleet::Fleet.Repository.Slug? {
            Fleet::Fleet.Repository.Slug(identity.prefix { $0 != "@" })
        }
    }
#endif
