#if Command
    import JSON
    import Fleet
    import Sweep
    import Version

    extension Fleet.Application.Tag {
        struct Takers: Swift.Sendable, Swift.Equatable {
            var taken: [Swift.String: Swift.Set<Swift.String>]
        }
    }

    extension Fleet.Application.Tag.Takers {
        init(_ catalogue: Swift.String) throws(Fleet::Fleet.Error) {
            let document: JSON
            do throws(JSON.Error) {
                document = try JSON.parse(catalogue)
            } catch {
                throw .configuration("census's catalogue is not JSON: \(error)")
            }
            guard let entries = document.rows(named: "entries") else {
                throw .configuration("census's catalogue holds no entries array")
            }
            var taken: [Swift.String: Swift.Set<Swift.String>] = [:]
            for entry in entries {
                guard let repository = Swift.String(entry["repository"] as JSON?), let takers = entry["taken"].array else { continue }
                taken[repository.lowercased()] = Swift.Set(takers.compactMap { Swift.String($0 as JSON?)?.lowercased() })
            }
            self.init(taken: taken)
        }

        static func breaking(in snapshot: [Fleet.Application.Tag.Pin]) -> [Fleet.Application.Tag.Pin] {
            snapshot.filter { pin in
                guard pin.role == .row, let version = pin.version, let earlier = pin.earlier else { return false }
                return Sweep::Sweep.Release.breaks(earlier, in: version)
            }
        }

        func reasons(of snapshot: [Fleet.Application.Tag.Pin]) -> [Swift.String: [Swift.String]] {
            var reasons: [Swift.String: [Swift.String]] = [:]
            for pin in Self.breaking(in: snapshot) {
                guard let takers = left(by: pin, in: snapshot) else {
                    reasons[pin.name] = ["\(Self.change(of: pin)), and census's catalogue does not say what takes it"]
                    continue
                }
                let own = takers.filter { $0.hasPrefix(Self.owner) }.map { Swift.String($0.dropFirst(Self.owner.count)) }
                guard !own.isEmpty else { continue }
                reasons[pin.name] = ["\(Self.change(of: pin)), and these take it and are not in the release: \(own.joined(separator: ", "))"]
            }
            return reasons
        }

        func notes(on snapshot: [Fleet.Application.Tag.Pin]) -> [Swift.String] {
            Self.breaking(in: snapshot).compactMap { pin in
                let others = (left(by: pin, in: snapshot) ?? []).filter { !$0.hasPrefix(Self.owner) }
                guard !others.isEmpty else { return nil }
                return "\(pin.name): \(Self.change(of: pin)); outside \(Fleet.organization), these take it: \(others.joined(separator: ", "))"
            }
        }

        private static var owner: Swift.String { "\(Fleet.organization)/".lowercased() }

        private static func change(of pin: Fleet.Application.Tag.Pin) -> Swift.String {
            "\(pin.version?.description ?? "") breaks \(pin.earlier?.description ?? "")"
        }

        private func left(by pin: Fleet.Application.Tag.Pin, in snapshot: [Fleet.Application.Tag.Pin]) -> [Swift.String]? {
            let released = Swift.Set(snapshot.filter { $0.role == .row }.map { Self.owner + $0.name.lowercased() })
            return taken[Self.owner + pin.name.lowercased()].map { $0.subtracting(released).sorted() }
        }
    }
#endif
