#if Command
    package import Command
    import Fleet

    extension Fleet.Application.Allocations {
        package struct Limit: Sendable, Hashable {
            let whole: Swift.UInt16

            init?(_ seconds: Swift.Int) {
                guard let whole = Swift.UInt16(exactly: seconds), whole > 0 else { return nil }
                self.whole = whole
            }
        }
    }

    extension Fleet.Application.Allocations.Limit {
        var seconds: Swift.Int { Swift.Int(whole) }

        var quiet: Swift.Int { 2 * Swift.Int(whole) + 30 + 240 }
    }

    extension Fleet.Application.Allocations.Limit: Argument.Codable {
        package init?(argument: Swift.String) {
            guard let seconds = Swift.Int(argument) else { return nil }
            self.init(seconds)
        }

        package var argument: Swift.String { "\(whole)" }
    }

    extension Fleet.Application.Allocations.Limit: ExpressibleByIntegerLiteral {
        package init(integerLiteral value: Swift.UInt16) { whole = value }
    }
#endif
