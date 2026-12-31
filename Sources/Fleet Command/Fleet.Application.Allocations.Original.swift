#if Command
    internal import Fleet_Counted
    internal import Source
    internal import Source_Swift
    import Product_Macro
    import Fleet

    extension Fleet.Application.Allocations {
        @Memberwise
        struct Original {
            let commit: Swift.String
            let name: Swift.String
            var source: Source
            var countings: [Counting]
            var isBuilt: Swift.Bool = false
        }
    }

    extension Fleet.Application.Allocations.Original {
        mutating func share(with fork: inout [Fleet.Application.Allocations.Counting]) {
            for index in countings.indices {
                guard let other = fork.firstIndex(where: { $0.library.target == countings[index].library.target }) else { continue }
                let shared = Source::Source.Swift.Types.Shared(
                    original: (countings[index].declarations, countings[index].types),
                    fork: (fork[other].declarations, fork[other].types)
                )
                countings[index].share(shared)
                fork[other].share(shared)
            }
        }

        mutating func spend(with fork: [Fleet.Application.Allocations.Counting]) {
            for index in countings.indices {
                guard let other = fork.first(where: { $0.library.target == countings[index].library.target }) else { continue }
                countings[index].share(other.types.shared, spent: other.spent)
            }
        }
    }
#endif
