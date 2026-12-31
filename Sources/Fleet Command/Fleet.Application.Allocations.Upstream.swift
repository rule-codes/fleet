#if Command
    import Git
    import Fleet
    import Fleet_Counted

    extension Fleet.Application.Allocations {
        enum Upstream {
            case unavailable(Fleet::Fleet.Counted.Baseline)
            case fetched(Original)
        }
    }

    extension Fleet.Application.Allocations.Upstream {
        var commit: Swift.String? {
            guard case .fetched(let original) = self else { return nil }
            return original.commit
        }

        func narrowed(to countings: [Fleet.Application.Allocations.Counting]) -> Self {
            guard case .fetched(var original) = self else { return self }
            let targets = Swift.Set(countings.map(\.library.target))
            original.countings.removeAll { !targets.contains($0.library.target) }
            return .fetched(original)
        }

        func joined(_ parts: [Fleet::Fleet.Counted.Baseline]) -> Fleet::Fleet.Counted.Baseline {
            if let found = parts.first(where: { $0.unavailable != nil }) ?? parts.first { return found }
            if case .unavailable(let baseline) = self { return baseline }
            return .init(commit: commit.flatMap { Git::Git.Object.ID(rawValue: $0) })
        }
    }
#endif
