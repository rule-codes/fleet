#if Command
    internal import Fleet

    extension Fleet.Trap {
        struct Fraction: Hashable {
            var low: Swift.Double
            var high: Swift.Double
            var isBlank: Swift.Bool

            init(_ low: Swift.Double, _ high: Swift.Double, isBlank: Swift.Bool = false) {
                self.low = low
                self.high = high
                self.isBlank = isBlank
            }
        }
    }

    extension Fleet.Trap.Fraction {
        init?(literal text: Swift.String, _ width: Width) {
            guard let value = Swift.Double(text.filter { $0 != "_" }) else { return nil }
            let isWhole = text.hasPrefix("0x") || value == value.rounded() && value.magnitude < 0x1p53
            let isExact = isWhole && (width == .double || Swift.Double(Swift.Float(value)) == value)
            let number = isExact ? Self(value, value) : .init(value.nextDown, value.nextUp)
            self = isExact || width == .double ? number : number.widened
        }

        static var any: Self { .init(-.infinity, .infinity, isBlank: true) }

        var isKnown: Swift.Bool { self != .any }

        var truncated: Fleet.Trap.Interval? {
            guard !isBlank, let first = Swift.Int128(exactly: low.rounded(.towardZero)), let last = Swift.Int128(exactly: high.rounded(.towardZero)) else { return nil }
            return .init(first, last)
        }

        func joined(_ other: Self) -> Self {
            .init(Swift.min(low, other.low), Swift.max(high, other.high), isBlank: isBlank || other.isBlank)
        }

        func from(_ bound: Swift.Double) -> Self { .init(Swift.max(low, bound), Swift.max(high, bound), isBlank: isBlank) }

        func upTo(_ bound: Swift.Double) -> Self { .init(Swift.min(low, bound), Swift.min(high, bound), isBlank: isBlank) }

        var present: Self { .init(low, high) }

        var finite: Self { .init(Swift.max(low, -Swift.Double.greatestFiniteMagnitude), Swift.min(high, Swift.Double.greatestFiniteMagnitude)) }

        var magnitude: Self {
            .init(low <= 0 && high >= 0 ? 0 : Swift.min(low.magnitude, high.magnitude), Swift.max(low.magnitude, high.magnitude), isBlank: isBlank)
        }

        var isFinite: Swift.Bool { !isBlank && low.isFinite && high.isFinite }

        var widened: Self {
            .init(Swift.Double(Swift.Float(low).nextDown), Swift.Double(Swift.Float(high).nextUp), isBlank: isBlank)
        }

        func met(_ other: Self) -> Self {
            let least = Swift.max(low, other.low)
            return .init(least, Swift.max(least, Swift.min(high, other.high)), isBlank: isBlank && other.isBlank)
        }

        var negated: Self { .init(-high, -low, isBlank: isBlank) }

        func lesser(_ other: Self) -> Self {
            .init(Swift.min(low, other.low), other.isBlank ? high : Swift.min(high, other.high), isBlank: isBlank)
        }

        func greater(_ other: Self) -> Self {
            .init(other.isBlank ? low : Swift.max(low, other.low), Swift.max(high, other.high), isBlank: isBlank)
        }

        func least(_ other: Self) -> Self {
            let most = isBlank == other.isBlank ? isBlank ? Swift.max(high, other.high) : Swift.min(high, other.high) : isBlank ? other.high : high
            return .init(Swift.min(low, other.low), most, isBlank: isBlank && other.isBlank)
        }

        func rounded(_ rule: Swift.FloatingPointRoundingRule) -> Self {
            .init(low.rounded(rule), high.rounded(rule), isBlank: isBlank)
        }

        func applying(_ sign: Swift.String, _ other: Self) -> Self? {
            let blank = isBlank || other.isBlank
            let isBounded = low.isFinite && high.isFinite
            let isOtherBounded = other.low.isFinite && other.high.isFinite
            switch sign {
            case "-": return applying("+", other.negated)

            case "+":
                let isOpposed = low == -.infinity && other.high == .infinity || high == .infinity && other.low == -.infinity
                let first = low + other.low
                let last = high + other.high
                guard !first.isNaN, !last.isNaN else { return .any }
                return .init(first, last, isBlank: blank || isOpposed)

            case "*":
                let isLost = low <= 0 && high >= 0 && !isOtherBounded || other.low <= 0 && other.high >= 0 && !isBounded
                let ends = [(low, other.low), (low, other.high), (high, other.low), (high, other.high)].map { $0 == 0 || $1 == 0 ? 0 : $0 * $1 }
                return ends.min().flatMap { first in ends.max().map { .init(first, $0, isBlank: blank || isLost) } }

            case "/":
                guard other.low > 0 || other.high < 0, isOtherBounded || isBounded else { return .any }
                let ends = [low / other.low, low / other.high, high / other.low, high / other.high]
                return ends.min().flatMap { first in ends.max().map { .init(first, $0, isBlank: blank) } }

            default: return nil
            }
        }
    }
#endif
