#if Command
    package import Fleet

    extension Fleet.Limits {
        package enum Verdict: Hashable, Sendable {
            case slow(Swift.Duration)
            case waits(wall: Swift.Duration, processor: Swift.Duration)
        }
    }

    extension Fleet.Limits.Verdict {
        package init?(_ reruns: [Fleet.Limits.Cost]) {
            guard let wall = reruns.map(\.wall).min(), let processor = reruns.map(\.processor).min(), wall >= Fleet.Limits.test else { return nil }
            if processor > Fleet.Limits.test {
                self = .slow(processor)
            } else if processor < Fleet.Limits.test / 2 {
                self = .waits(wall: wall, processor: processor)
            } else {
                return nil
            }
        }
    }
#endif
