#if Command
    internal import Fleet

    extension Fleet.Fork.Closure.Surface {
        struct File {
            var imports: [Swift.String: Access] = [:]
            var signatures: Swift.Set<Swift.String> = []
        }
    }
#endif
