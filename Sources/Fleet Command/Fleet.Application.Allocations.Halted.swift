#if Command
    import Fleet

    extension Fleet.Application.Allocations {
        struct Halted: Swift.Hashable {
            let test: Swift.String
            let name: Swift.String
            let why: Swift.String
        }
    }

    extension Fleet.Application.Allocations.Halted {
        var text: Swift.String { "the hand-written counted call \"\(test)\" \(why)" }

        var pattern: Swift.String {
            "/`?" + name.map { "\\^$.|?*+()[]{}".contains($0) ? "\\\($0)" : "\($0)" }.joined() + "`?\\("
        }
    }
#endif
