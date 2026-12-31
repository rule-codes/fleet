#if Command
    package import Source
    package import Source_Identity
    import ECMA_48
    package import Git
    package import Fleet
    package import Fleet_Coverage

    extension Fleet {
        package struct Break: Sendable, Hashable {
            package let kind: Kind
            package let file: Git::Git.Path
            package let position: Fleet.Coverage.Position
            package let last: Swift.Int
            let declared: Swift.ClosedRange<Swift.Int>?
            package let change: Swift.String
            package let isPublic: Swift.Bool
            package let place: Source::Source.Identity
            let span: Swift.Range<Swift.Int>
            let pieces: [Piece]
        }
    }

    extension Fleet.Break {
        package func isOn(_ changes: Changes) -> Swift.Bool { changes.holds(file, position.line, through: last) }

        package static func chosen(_ breaks: [Self], in regions: [Fleet.Coverage.Region]) -> [Self] {
            let own = Dictionary(grouping: regions, by: \.file)
            let ran = breaks.filter { Fleet.Coverage.Region.ran($0.position, in: own[$0.file] ?? []) }
            var chosen: [Self] = []
            for candidate in ran.sorted(by: { ($0.file, $0.position.line, $0.kind, $0.position) < ($1.file, $1.position.line, $1.kind, $1.position) }) {
                if let last = chosen.last, last.file == candidate.file, last.position.line == candidate.position.line { continue }
                chosen.append(candidate)
            }
            return chosen
        }

        package typealias Refused = (named: Swift.Set<Swift.Int>, beside: Swift.Set<Swift.Int>)

        package static func refused(_ output: Swift.String, root: Swift.String, breaks: [Swift.Int: Self]) -> Refused {
            var refused: Refused = ([], [])
            for line in ECMA.`48`.Control.stripping(output).split(separator: "\n") {
                guard let error = line.firstRange(of: ": error: ") else { continue }
                let before = line[..<error.lowerBound]
                guard let start = before.firstRange(of: root + "/") else { continue }
                let place = before[start.upperBound...].split(separator: ":")
                guard place.count >= 2, let number = Swift.Int(place[1]) else { continue }
                let own = breaks.filter { $0.value.file.description == place[0] }
                let earlier = own.filter { $0.value.position.line <= number }
                let holding = earlier.filter { number <= $0.value.last }
                let around = own.filter { $0.value.declared?.contains(number) == true }
                let isLong = line[error.upperBound...].contains("unable to type-check this expression in reasonable time")
                if !around.isEmpty, isLong || holding.isEmpty && !around.contains(where: { $0.value.position.line <= number }) {
                    refused.beside.formUnion(around.keys)
                    continue
                }
                guard let nearest = (holding.isEmpty ? earlier : holding).max(by: { $0.value.position < $1.value.position }) else { continue }
                refused.named.insert(nearest.key)
            }
            refused.beside.subtract(refused.named)
            return refused
        }
    }
#endif
