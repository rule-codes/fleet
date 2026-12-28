#if Command
    internal import Fleet

    extension Fleet.Composition.Log {
        package static func resolved(in text: Swift.String) -> [Swift.String] {
            var seen: Swift.Set<Swift.String> = []
            return plain(text).split(separator: "\n").compactMap { line in
                guard let start = line.firstRange(of: "Working copy of ") else { return nil }
                let resolved = Swift.String(line[start.lowerBound...])
                return resolved.contains(" resolved at ") && seen.insert(resolved).inserted ? resolved : nil
            }
        }
    }
#endif
