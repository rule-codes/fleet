#if Command
    import Fleet

    extension Fleet.Sweep.Batch.Known {
        struct Place: Swift.Hashable {
            let row: Fleet.Repository.Slug
            let platform: Swift.String
            let count: Swift.Int
        }
    }
#endif
