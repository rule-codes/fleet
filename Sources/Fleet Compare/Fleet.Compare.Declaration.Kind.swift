#if Command
    import Fleet

    extension Fleet.Compare.Declaration {
        package enum Kind: Sendable, Hashable {
            case function
            case initializer
            case property
        }
    }
#endif
