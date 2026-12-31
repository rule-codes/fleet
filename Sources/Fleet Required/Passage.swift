#if Command
    struct Passage {
        let names: Swift.Set<Swift.String>
        let isBinding: Swift.Bool
        var passed: Swift.Set<Swift.String> = []
        var others = 0
        var constants = 0
    }
#endif
