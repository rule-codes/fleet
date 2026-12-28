#if Command
    package import JSON
    internal import Fleet

    extension Fleet.Sweep {
        package struct Times: Swift.Sendable, Swift.Equatable {
            package let seconds: [Swift.String: Swift.Int]

            package init(seconds: [Swift.String: Swift.Int]) {
                self.seconds = seconds
            }

            package init(results: [JSON]) {
                var seconds: [Swift.String: Swift.Int] = [:]
                for result in results {
                    guard let spent = Swift.Int(result["seconds"]) else { continue }
                    let name = Swift.String(result["name"])
                    seconds[name] = Swift.max(seconds[name] ?? 0, spent)
                }
                self.init(seconds: seconds)
            }

            package init(json: JSON) {
                var seconds: [Swift.String: Swift.Int] = [:]
                for (name, spent) in json.object ?? [] { seconds[name] = Swift.Int(spent) }
                self.init(seconds: seconds)
            }
        }
    }

    extension Fleet.Sweep.Times {
        package var json: JSON {
            .object(seconds.sorted { $0.key < $1.key }.map { ($0.key, .number($0.value)) })
        }

        package func most(of deadline: Swift.Int) -> Swift.Set<Swift.String> {
            Swift.Set(seconds.filter { $0.value > deadline / 2 }.keys)
        }
    }
#endif
