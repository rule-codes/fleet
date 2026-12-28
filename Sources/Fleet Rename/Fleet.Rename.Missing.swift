#if Command
    import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Rename {

        struct Missing: Swift.Error {
            let index: Swift.Int
        }
    }
#endif
