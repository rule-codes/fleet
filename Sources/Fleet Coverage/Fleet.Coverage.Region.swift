#if Command
    import Product_Macro
    package import Git
    package import Fleet

    extension Fleet.Coverage {
        @Memberwise
        package struct Region: Sendable, Hashable {
            package let file: Git::Git.Path
            package let start: Position
            package let end: Position
            package let count: Swift.Int
        }
    }

    extension Fleet.Coverage.Region {
        package func holds(_ position: Fleet.Coverage.Position) -> Swift.Bool { start <= position && position < end }

        package func holds(_ other: Self) -> Swift.Bool {
            file == other.file && start <= other.start && other.end <= end && (start, end) != (other.start, other.end)
        }

        package func text(in source: Swift.String) -> Swift.String {
            let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
            guard start.line >= 1, start.column >= 1, end.column >= 1, end.line <= lines.count, start.line <= end.line else { return "" }
            var held = lines.prefix(end.line).dropFirst(start.line - 1).map(\.utf8)
            if let last = held.popLast() { held.append(last.prefix(end.column - 1)) }
            if let first = held.first { held = [first.dropFirst(start.column - 1)] + held.dropFirst() }
            return held.flatMap { Swift.String(decoding: $0, as: Swift.UTF8.self).split(separator: " ") }.joined(separator: " ")
        }

        static func innermost(at position: Fleet.Coverage.Position, in regions: [Self]) -> Self? {
            regions.filter { $0.holds(position) }.max { ($0.start, $1.end) < ($1.start, $0.end) }
        }

        package static func ran(_ position: Fleet.Coverage.Position, in regions: [Self]) -> Swift.Bool {
            (innermost(at: position, in: regions)?.count ?? 0) > 0
        }

        package static func outermost(_ regions: [Self]) -> [Self] {
            regions.filter { region in !regions.contains { $0.holds(region) } }
        }
    }
#endif
