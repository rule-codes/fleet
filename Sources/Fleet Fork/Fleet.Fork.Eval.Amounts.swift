#if Command
    internal import JSON
    package import Fleet

    extension Fleet.Fork.Eval {
        package struct Amounts: Swift.Sendable, Swift.Hashable {
            package var values: [Fleet.Fork.Eval.Metric: Swift.Int]

            package init(_ values: [Fleet.Fork.Eval.Metric: Swift.Int] = [:]) {
                self.values = values
            }
        }
    }

    extension Fleet.Fork.Eval.Amounts {
        package init?(probe text: Swift.String) {
            self.init()
            for line in text.split(separator: "\n") {
                guard let json = Self.object(line) else { continue }
                for metric in Fleet.Fork.Eval.Metric.allCases {
                    guard let value = Swift.Int(json[metric.rawValue]), value > 0 else { continue }
                    guard let sum = Self.sum(values[metric, default: 0], value) else { return nil }
                    values[metric] = sum
                }
            }
            if values.isEmpty { return nil }
        }

        package init?(thresholds text: Swift.String) {
            guard let json = Self.object(text[...]) else { return nil }
            let names: [(Swift.String, Fleet.Fork.Eval.Metric)] = [
                ("mallocCountTotal", .allocations), ("instructions", .instructions), ("cpuTotal", .cpu), ("wallClock", .wall),
            ]
            self.init()
            for (name, metric) in names {
                if let value = Swift.Int(json[name]), value > 0 || metric == .allocations { values[metric] = value }
            }
            if values.isEmpty { return nil }
        }

        package static func instructions(valgrind text: Swift.String) -> Swift.Int? {
            var counts: [Swift.Int] = []
            for line in text.split(separator: "\n") {
                guard line.hasPrefix("=="), let found = line.firstRange(of: "refs:"), line[..<found.lowerBound].contains(" I ") else { continue }
                guard let count = Swift.Int(line[found.upperBound...].filter(\.isNumber)) else { continue }
                counts.append(count)
            }
            return counts.isEmpty ? nil : counts.reduce(0) { total, count in total.flatMap { Self.sum($0, count) } }
        }

        package static func nanoseconds(collections text: Swift.String) -> Swift.Int? {
            guard let json = Self.object(text[...]) else { return nil }
            let samples = (json["tasks"].array ?? []).flatMap { ($0["results"].object ?? []).flatMap { $0.value.array ?? [] } }
            return samples.compactMap { sample -> Swift.Int? in
                guard let seconds = Swift.Int(sample[0]), let attoseconds = Swift.Int(sample[1]) else { return nil }
                let (whole, isOver) = seconds.multipliedReportingOverflow(by: 1_000_000_000)
                return isOver ? nil : Self.sum(whole, attoseconds / 1_000_000_000)
            }
            .min()
        }

        package func measured(_ metric: Fleet.Fork.Eval.Metric) -> Swift.Int? {
            guard let value = values[metric] else { return nil }
            guard value == 0 else { return value }
            return metric == .allocations && values[.cpu] != 0 ? value : nil
        }

        package func least(_ other: Self) -> Self {
            .init(values.merging(other.values, uniquingKeysWith: Swift.min))
        }

        package func less(_ floor: Self, over passes: Swift.Int = 1) -> Self {
            guard passes > 0 else { return .init() }
            var left: [Fleet.Fork.Eval.Metric: Swift.Int] = [:]
            for (metric, value) in values {
                guard let least = floor.values[metric], metric != .allocations || value >= least else { continue }
                let (more, isOver) = value.subtractingReportingOverflow(least)
                if !isOver { left[metric] = Swift.max(0, more) / passes }
            }
            return .init(left)
        }

        private static func sum(_ first: Swift.Int, _ second: Swift.Int) -> Swift.Int? {
            let (sum, isOver) = first.addingReportingOverflow(second)
            return isOver ? nil : sum
        }

        private static func object(_ text: Swift.Substring) -> JSON? {
            do throws(JSON.Error) {
                let json = try JSON.parse(Swift.String(text))
                return json.isObject ? json : nil
            } catch {
                return nil
            }
        }
    }
#endif
