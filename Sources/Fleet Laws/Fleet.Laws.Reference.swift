#if Command
    internal import Fleet

    extension Fleet.Laws {
        struct Reference: Hashable {
            let path: [Swift.String]
            let scope: [Swift.String]
        }
    }
#endif
