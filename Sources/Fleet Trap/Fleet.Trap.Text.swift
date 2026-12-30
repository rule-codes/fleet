#if Command
    internal import Fleet
    internal import SwiftParser
    internal import SwiftSyntax
    internal import Diagnostic
    internal import Source
    internal import Text

    extension Fleet.Trap {
        struct Text {
            private let bytes: [Swift.UInt8]
            private var ends: [Swift.Int: Swift.Int] = [:]
            private let file: Diagnostic.File
            private let outer: [Outer]
            private let names: [(start: Swift.Int, name: Swift.String)]

            init(_ text: Swift.String) {
                bytes = Swift.Array(text.utf8)
                let tree = Parser.parse(source: text)
                var names: [(start: Swift.Int, name: Swift.String)] = []
                for token in tree.tokens(viewMode: .sourceAccurate) {
                    ends[token.positionAfterSkippingLeadingTrivia.utf8Offset] = token.endPositionBeforeTrailingTrivia.utf8Offset
                    if case .identifier(let name) = token.tokenKind {
                        names.append((token.positionAfterSkippingLeadingTrivia.utf8Offset, Swift.String(name.filter { $0 != "`" })))
                    }
                }
                self.names = names
                file = Diagnostic.File(content: text)
                outer = Outer.all(in: Syntax(tree))
            }
        }
    }

    extension Fleet.Trap.Text {
        func quoted(_ start: Swift.Int, _ end: Swift.Int) -> Swift.String {
            guard start >= 0 else { return "" }
            return Swift.String(decoding: bytes.prefix(Swift.max(0, ends[end] ?? end &+ 1)).dropFirst(start), as: Swift.UTF8.self)
        }

        func outside(_ offset: Swift.Int) -> [Swift.String] {
            outer.filter { $0.range.contains(offset) }.map(\.header)
        }

        func property(at offset: Swift.Int) -> [Swift.String] {
            let around = outer.filter { $0.range.contains(offset) }
            return around.dropLast().map(\.header) + [around.last?.text ?? ""]
        }

        func shape(at offset: Swift.Int) -> Shape? { outer.last { $0.range.contains(offset) && $0.shape != nil }?.shape }

        func name(at offset: Swift.Int) -> Swift.String? { outer.last { $0.range.contains(offset) && $0.shape != nil }?.name }

        func words(_ start: Swift.Int, _ end: Swift.Int) -> Swift.Set<Swift.String> {
            .init(names.drop { $0.start < start }.prefix { $0.start <= end }.map(\.name))
        }

        func words(at offset: Swift.Int) -> Swift.Set<Swift.String> {
            outer.last { $0.range.contains(offset) }.map { words($0.range.lowerBound, $0.range.upperBound) } ?? []
        }

        func around(_ offset: Swift.Int) -> Swift.Set<Swift.String> {
            outer.filter { $0.range.contains(offset) }.reduce(into: []) { $0.formUnion($1.words) }
        }

        func position(_ offset: Swift.Int) -> (line: Swift.Int, column: Swift.Int) {
            let location = file.location(at: Text::Text.Position(_unchecked: Ordinal(Swift.UInt(clamping: offset))))
            return (Swift.Int(clamping: location.line.underlying), Swift.Int(bitPattern: location.column.underlying))
        }
    }
#endif
