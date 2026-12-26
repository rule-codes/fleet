#if Command
    import Rule

    extension Rule.Application.Benchmark {
        struct Runs: Swift.Sendable, Swift.Hashable {
            let nanoseconds: [Swift.Double]

            init?(_ nanoseconds: [Swift.Double]) {
                guard !nanoseconds.isEmpty else { return nil }
                self.nanoseconds = nanoseconds.sorted()
            }
        }
    }

    extension Rule.Application.Benchmark.Runs {
        var least: Swift.Double { nanoseconds[0] }
        var most: Swift.Double { nanoseconds[nanoseconds.indices.upperBound - 1] }

        var median: Swift.Double {
            let middle = nanoseconds.count / 2
            return nanoseconds.count.isMultiple(of: 2) ? (nanoseconds[middle - 1] + nanoseconds[middle]) / 2 : nanoseconds[middle]
        }

        static func measured(in output: Swift.String) -> [Swift.String: Swift.Double] {
            var values: [Swift.String: [Swift.Double]] = [:]
            for line in output.split(whereSeparator: \.isNewline) {
                guard let match = line.firstMatch(of: /benchmark (?<name>.+): (?<value>[0-9][0-9.eE+\-]*) ns per operation/),
                    let value = Swift.Double(match.value)
                else { continue }
                values[Swift.String(match.name), default: []].append(value)
            }
            return values.compactMapValues { Self($0)?.median }
        }
    }
#endif
