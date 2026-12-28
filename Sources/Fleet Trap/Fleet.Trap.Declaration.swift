#if Command
    internal import Fleet

    extension Fleet.Trap {
        package struct Declaration {
            package let usr: Swift.String
            package let name: Swift.String
            package let module: Swift.String
            package let own: Swift.Bool
            var requirement = false
            var overridable = false
            var unowned = false
            var hiddenProtocol = false
            var opened = false
            var parameters: [Swift.String] = []
        }
    }
#endif
