#if Command
    package import Git
    package import Fleet
    internal import SwiftOperators
    internal import SwiftParser
    internal import SwiftSyntax

    extension Fleet.Break {
        package struct Source: Sendable {
            package let breaks: [Fleet.Break]
            let bytes: [Swift.UInt8]

            package init(_ text: Swift.String, file: Git::Git.Path, uses: Fleet.Break.Uses? = nil, platform: Fleet.Break.Platform = .init()) {
                bytes = Swift.Array(text.utf8)
                let tree = OperatorTable.standardOperators.foldAll(Parser.parse(source: text)) { _ in }
                let converter = SourceLocationConverter(fileName: file.rawValue, tree: tree)
                let own = uses.map { Fleet.Break.Uses([Syntax(tree)], errors: $0.errors) } ?? Fleet.Break.Uses([text])
                let visitor = Visitor(file: file, converter: converter, uses: uses ?? own, own: own, platform: platform)
                visitor.walk(tree)
                breaks = visitor.breaks
            }
        }
    }

    extension Fleet.Break.Source {
        package func written(_ breaks: [Swift.Int: Fleet.Break]) -> Swift.String {
            let ordered = breaks.sorted { ($0.value.span.lowerBound, $1.value.span.upperBound, $0.key) < ($1.value.span.lowerBound, $0.value.span.upperBound, $1.key) }
            return Swift.String(decoding: rendered(0..<bytes.count, ordered[...]), as: Swift.UTF8.self)
        }

        private func rendered(_ span: Swift.Range<Swift.Int>, _ breaks: Swift.ArraySlice<(key: Swift.Int, value: Fleet.Break)>) -> [Swift.UInt8] {
            var result: [Swift.UInt8] = []
            var position = span.lowerBound
            var rest = breaks
            while let (number, change) = rest.popFirst() {
                guard change.span.lowerBound >= position, change.span.upperBound <= span.upperBound else { continue }
                result += text(position, change.span.lowerBound)
                for piece in change.pieces {
                    switch piece {
                    case .text(let text): result += text.utf8
                    case .number: result += "\(number)".utf8
                    case .source(let inner): result += rendered(inner, rest)
                    }
                }
                position = change.span.upperBound
            }
            return result + text(position, span.upperBound)
        }

        private func text(_ start: Swift.Int, _ end: Swift.Int) -> Swift.ArraySlice<Swift.UInt8> {
            bytes.prefix(Swift.max(end, 0)).dropFirst(Swift.max(start, 0))
        }
    }
#endif
