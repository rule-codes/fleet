#if Command
    import Fleet

    extension Fleet.Application.Benchmark {
        struct Runs: Swift.Sendable, Swift.Hashable {
            let count: Swift.Int
            let least: Swift.Double
            let median: Swift.Double
            let most: Swift.Double

            init?(_ nanoseconds: [Swift.Double]) {
                let sorted = nanoseconds.sorted()
                guard let least = sorted.first, let most = sorted.last else { return nil }
                var middle = sorted[...]
                while middle.count > 2 { middle = middle.dropFirst().dropLast() }
                self.count = sorted.count
                self.least = least
                self.median = middle.reduce(0, +) / Swift.Double(middle.count)
                self.most = most
            }
        }
    }

    extension Fleet.Application.Benchmark.Runs {
        static func measured(in output: Swift.String) -> [Swift.String: Swift.Double] {
            var values: [Swift.String: [Swift.Double]] = [:]
            for line in output.split(whereSeparator: \.isNewline) {
                let parts = line.split(separator: " ns per operation", omittingEmptySubsequences: false)
                guard parts.count > 1, let named = parts.first?.split(separator: "benchmark ", maxSplits: 1, omittingEmptySubsequences: false), named.count > 1 else { continue }
                let fields = named.dropFirst().joined().split(separator: ": ", omittingEmptySubsequences: false)
                let name = fields.dropLast().joined(separator: ": ")
                guard !name.isEmpty, let text = fields.last, text.first?.isNumber == true, text.allSatisfy("0123456789.eE+-".contains), let value = Swift.Double(text)
                else { continue }
                values[name, default: []].append(value)
            }
            return values.compactMapValues { Self($0)?.median }
        }
    }
#endif
