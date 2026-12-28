#if Command
    package import Fleet
    import Source_Measurement

    extension Fleet::Fleet.Source.Subject {
        package var repository: Fleet::Fleet.Repository.Slug? {
            Fleet::Fleet.Repository.Slug(identity.prefix { $0 != "@" })
        }
    }
#endif
