#if Command
    import Rule

    extension Rule.Application.Allocations {
        struct Halted: Swift.Hashable {
            let test: Swift.String
            let name: Swift.String
            let why: Swift.String
        }
    }

    extension Rule.Application.Allocations.Halted {
        var text: Swift.String { "the hand-written counted call \"\(test)\" \(why)" }

        var pattern: Swift.String {
            "/`?" + name.map { "\\^$.|?*+()[]{}".contains($0) ? "\\\($0)" : "\($0)" }.joined() + "`?\\("
        }
    }
#endif
