#if Command
    package import JSON
    package import Fleet
    package import Fleet_Composition
    package import Sweep

    extension Fleet.Sweep {
        package struct Stored: Swift.Sendable, Swift.Equatable {
            package private(set) var results: [Swift.String: [Sweep::Sweep.Result]]

            package init(_ results: [Swift.String: [Sweep::Sweep.Result]] = [:]) {
                self.results = results
            }
        }
    }

    extension Fleet.Sweep.Stored {
        static let most = 4

        package init(json: JSON) throws(JSON.Error) {
            var results: [Swift.String: [Sweep::Sweep.Result]] = [:]
            for each in Fleet.Sweep.items(json["results"]) {
                let result = try Sweep::Sweep.Result(json: each)
                results["\(result.owner)/\(result.name)", default: []].append(result)
            }
            self.init(results)
        }

        package var json: JSON {
            get throws(JSON.Error) {
                let sorted = results.sorted { $0.key < $1.key }.flatMap(\.value)
                return .object([("results", .array(try sorted.map { each throws(JSON.Error) in try each.json }))])
            }
        }

        package var text: Swift.String {
            get throws(JSON.Error) {
                let sorted = results.sorted { $0.key < $1.key }.flatMap(\.value)
                let lines = try sorted.map { each throws(JSON.Error) in try each.json.serialize() }
                return "{\"results\":[\n\(lines.joined(separator: "\n,\n"))\n]}\n"
            }
        }

        package func result(
            of name: Swift.String,
            owner: Swift.String,
            in graph: [Swift.String: Fleet.Composition.Plan.Node],
            newest: [Swift.String: Swift.String],
            unresolved: Swift.Bool = false,
            compiler: Swift.String,
            machine: Swift.String,
            check: Swift.String
        ) -> Sweep::Sweep.Result? {
            guard let subject = Fleet.Sweep.Subject(name, in: graph) else { return nil }
            return results["\(owner)/\(name)"]?.last { result in
                guard Self.decides(result), let measured = result.measurement else { return false }
                let outside = Self.outside(measured.outside)
                guard subject.outside.allSatisfy({ outside[$0] != nil }), outside.allSatisfy({ newest[$0.key] == $0.value || (unresolved && $0.value == "unresolved") }) else { return false }
                return subject.measurement(resolved: outside, compiler: compiler, machine: machine, check: check).key == measured.key
            }
        }

        package mutating func keep(_ measured: [Sweep::Sweep.Result], origin: Sweep::Sweep.Result.Origin) -> [Swift.String] {
            var differences: [Swift.String] = []
            for result in measured where result.origin == nil && result.state != .notrun {
                guard let key = result.measurement?.key else { continue }
                let repository = "\(result.owner)/\(result.name)"
                var kept = results[repository] ?? []
                if let earlier = kept.last(where: { $0.measurement?.key == key }), earlier.state != result.state {
                    differences.append(
                        "\(repository) is \(result.state) in \(origin.run) and was \(earlier.state) in \(earlier.origin?.run ?? "an unnamed run") with the same measurement key: a test is unstable, or the key misses an input"
                    )
                }
                kept.removeAll { $0.measurement?.key == key }
                if Self.decides(result), !differences.contains(where: { $0.hasPrefix("\(repository) ") }) {
                    var result = result
                    result.origin = origin
                    kept.append(result)
                }
                results[repository] = kept.isEmpty ? nil : Swift.Array(Fleet.Sweep.last(Self.most, of: kept))
            }
            return differences
        }

        package static func decides(_ result: Sweep::Sweep.Result) -> Swift.Bool {
            (result.state == .green || result.state == .red) && result.proves && result.unstable?.isEmpty != false
        }

        package static func outside(_ text: Swift.String) -> [Swift.String: Swift.String] {
            Swift.Dictionary(
                text.split(separator: " ").compactMap { each in
                    guard let mark = each.lastIndex(of: "@") else { return nil }
                    return (Swift.String(each[..<mark]), Swift.String(each[each.index(after: mark)...]))
                },
                uniquingKeysWith: { _, last in last }
            )
        }
    }
#endif
