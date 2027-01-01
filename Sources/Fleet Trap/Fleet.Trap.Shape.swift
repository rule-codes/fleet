#if Command
    internal import Fleet
    internal import Path

    extension Fleet.Trap {
        struct Shape {
            let name: Swift.String
            let usr: Swift.String
            let file: File
            let module: Swift.String
            let own: Swift.Bool
            let start: Swift.Int
            let extends: Swift.Bool
            let conforms: Swift.Set<Swift.String>
            let refines: Swift.Set<Swift.String>
            let members: [Swift.String]
        }
    }

    extension Fleet.Trap.Shape {
        static var none: Self {
            .init(name: "", usr: "", file: .init(package: "", path: "none"), module: "", own: false, start: -1, extends: false, conforms: [], refines: [], members: [])
        }
    }
#endif
