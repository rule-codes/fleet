#if Command
    internal import Rule
    internal import SwiftParser
    internal import SwiftSyntax
    internal import Diagnostic
    internal import Source
    internal import Text

    extension Rule.Trap {
        struct Text {
            private let bytes: [Swift.UInt8]
            private var ends: [Swift.Int: Swift.Int] = [:]
            private let file: Diagnostic.File
            private let outer: [Outer]

            init(_ text: Swift.String) {
                bytes = Swift.Array(text.utf8)
                let tree = Parser.parse(source: text)
                for token in tree.tokens(viewMode: .sourceAccurate) {
                    ends[token.positionAfterSkippingLeadingTrivia.utf8Offset] = token.endPositionBeforeTrailingTrivia.utf8Offset
                }
                file = Diagnostic.File(content: text)
                outer = Outer.all(in: Syntax(tree))
            }
        }
    }

    extension Rule.Trap.Text {
        func quoted(_ start: Swift.Int, _ end: Swift.Int) -> Swift.String {
            let after = Swift.min(ends[end] ?? end + 1, bytes.count)
            guard start >= 0, start < after else { return "" }
            return Swift.String(decoding: bytes[start..<after], as: Swift.UTF8.self)
        }

        func outside(_ offset: Swift.Int) -> [Swift.String] {
            outer.filter { $0.range.contains(offset) }.map(\.header)
        }

        func property(at offset: Swift.Int) -> [Swift.String] {
            let around = outer.filter { $0.range.contains(offset) }
            return around.dropLast().map(\.header) + [around.last?.text ?? ""]
        }

        func position(_ offset: Swift.Int) -> (line: Swift.Int, column: Swift.Int) {
            let location = file.location(at: Text::Text.Position(_unchecked: Ordinal(Swift.UInt(offset))))
            return (Swift.Int(location.line.underlying), Swift.Int(bitPattern: location.column.underlying))
        }
    }
#endif
