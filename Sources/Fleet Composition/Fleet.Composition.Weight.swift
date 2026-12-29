#if Command
    import JSON
    import Package_Manager_Model
    package import Fleet

    extension Fleet.Composition {
        package struct Weight: Hashable, Sendable {
            package let module: Swift.String
            package let milliseconds: Swift.Int

            package init(module: Swift.String, milliseconds: Swift.Int) {
                self.module = module
                self.milliseconds = milliseconds
            }
        }
    }

    extension Fleet.Composition.Weight {
        package static let process = "time.swift-frontend."

        package static func all(in statistics: [Swift.String]) -> [Fleet.Composition.Weight] {
            var seconds: [Swift.String: Swift.Double] = [:]
            for text in statistics {
                let counters: JSON
                do throws(JSON.Error) { counters = try JSON.parse(text) } catch { continue }
                for (key, value) in counters.object ?? [] where key.hasPrefix(process) && (key.hasSuffix(".user") || key.hasSuffix(".sys")) {
                    let module = Swift.String(key.dropFirst(process.count).prefix { $0 != "-" })
                    guard !module.isEmpty, let spent = Swift.Double(value) else { continue }
                    seconds[module, default: 0] += spent
                }
            }
            return seconds.sorted { $0.key < $1.key }.compactMap { module, spent in
                Swift.Int(exactly: (spent * 1000).rounded()).map { .init(module: module, milliseconds: $0) }
            }
        }
    }

    extension Fleet.Composition {
        package func weights(of member: Member, among weights: [Swift.String: Fleet.Composition.Weight]) -> [Fleet.Composition.Weight] {
            let own = Swift.Set(member.manifest.targets.map { Member.module(of: $0.name) } + modules(of: member))
            return own.sorted().compactMap { weights[$0] }
        }
    }
#endif
