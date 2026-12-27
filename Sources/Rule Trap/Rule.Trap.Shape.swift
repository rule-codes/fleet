#if Command
    internal import Rule

    extension Rule.Trap {
        struct Shape {
            let name: Swift.String
            let usr: Swift.String
            let file: File
            let module: Swift.String
            let own: Swift.Bool
            let start: Swift.Int
            let extends: Swift.Bool
            let conforms: Swift.Set<Swift.String>
            let members: [Swift.String]
        }
    }
#endif
