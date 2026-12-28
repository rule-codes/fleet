#if Command
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Break {
        struct Spent: Hashable, Sendable {
            let milliseconds: Swift.UInt64

            private init(whole milliseconds: Swift.UInt64) { self.milliseconds = milliseconds }

            init(milliseconds: Swift.UInt32) { self.init(whole: Swift.UInt64(milliseconds)) }
        }
    }

    extension Fleet.Application.Break.Spent {
        static let zero = Self(milliseconds: 0)

        init?(_ duration: Swift.Duration) {
            guard let milliseconds = Swift.UInt32(exactly: (duration / .milliseconds(1)).rounded()) else { return nil }
            self.init(milliseconds: milliseconds)
        }

        static func += (sum: inout Self, spent: Self) { sum = sum + spent }

        var seconds: Swift.Int { Swift.Int(milliseconds / 1000 + 1) }

        var duration: Swift.Duration { .milliseconds(milliseconds) }

        var spelled: Swift.String { Fleet::Fleet.Limits.spelled(duration) }
    }

    extension Fleet.Application.Break.Spent {

        static func + (first: Self, second: Self) -> Self {
            .init(whole: first.milliseconds &+ second.milliseconds)
        }

        func less(_ other: Self) -> Self {
            let (left, isLess) = milliseconds.subtractingReportingOverflow(other.milliseconds)
            return .init(whole: isLess ? 0 : left)
        }
    }
#endif
