#if Command
    package import Fleet
    internal import SwiftParser
    internal import SwiftSyntax

    extension Fleet.Coverage {
        package struct Uncounted: Sendable {
            let loops: [Loop]

            package init(source: Swift.String) {
                let tree = Parser.parse(source: source)
                let visitor = Visitor(converter: SourceLocationConverter(fileName: "", tree: tree))
                visitor.walk(tree)
                loops = visitor.loops
            }
        }
    }

    extension Fleet.Coverage.Uncounted {
        typealias Span = Swift.Range<Fleet.Coverage.Position>
        typealias Loop = (start: Fleet.Coverage.Position, body: Span, counted: [Span])

        func loop(of position: Fleet.Coverage.Position) -> Loop? {
            guard let innermost = loops.filter({ $0.body.contains(position) }).max(by: { $0.start < $1.start }) else { return nil }
            return innermost.counted.contains { $0.contains(position) } ? nil : innermost
        }

        func counted(_ regions: [Fleet.Coverage.Region]) -> [Fleet.Coverage.Region] {
            let starts = Swift.Set(regions.map(\.start))
            func count(at position: Fleet.Coverage.Position, _ read: Swift.Int) -> Swift.Int {
                guard read == 0, let loop = loop(of: position), starts.contains(loop.body.lowerBound) else { return read }
                return count(at: loop.start, Fleet.Coverage.Region.innermost(at: loop.start, in: regions)?.count ?? 0)
            }
            return regions.map { .init(file: $0.file, start: $0.start, end: $0.end, count: count(at: $0.start, $0.count)) }
        }
    }

    extension Fleet.Coverage.Uncounted {
        private final class Visitor: SyntaxVisitor {
            let converter: SourceLocationConverter
            var loops: [Loop] = []

            init(converter: SourceLocationConverter) {
                self.converter = converter
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: ForStmtSyntax) -> SyntaxVisitorContinueKind {
                guard node.sequence.is(PackExpansionExprSyntax.self) else { return .visitChildren }
                let counters = Counters(viewMode: .sourceAccurate)
                counters.walk(node.body)
                loops.append(
                    (
                        position(node.forKeyword.positionAfterSkippingLeadingTrivia),
                        span(node.body.positionAfterSkippingLeadingTrivia, node.body.endPositionBeforeTrailingTrivia),
                        counters.spans.map { span($0.lowerBound, $0.upperBound) }
                    )
                )
                return .visitChildren
            }

            private func span(_ start: AbsolutePosition, _ end: AbsolutePosition) -> Span { position(start)..<position(end) }

            private func position(_ position: AbsolutePosition) -> Fleet.Coverage.Position {
                let place = converter.location(for: position)
                return .init(line: place.line, column: place.column)
            }
        }

        private final class Counters: SyntaxVisitor {
            var spans: [Swift.Range<AbsolutePosition>] = []

            private func counted(_ node: some SyntaxProtocol) -> SyntaxVisitorContinueKind {
                spans.append(node.positionAfterSkippingLeadingTrivia..<node.endPositionBeforeTrailingTrivia)
                return .skipChildren
            }

            override func visit(_ node: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
                guard let parent = node.parent else { return .visitChildren }
                if let branch = parent.as(IfExprSyntax.self) { return branch.body == node ? counted(node) : .visitChildren }
                if let loop = parent.as(ForStmtSyntax.self) { return loop.sequence.is(PackExpansionExprSyntax.self) ? .visitChildren : counted(node) }
                let own = [SyntaxKind.guardStmt, .whileStmt, .repeatStmt, .catchClause].contains(parent.kind)
                return own ? counted(node) : .visitChildren
            }

            override func visit(_ node: SwitchCaseSyntax) -> SyntaxVisitorContinueKind { counted(node) }

            override func visit(_ node: UnresolvedTernaryExprSyntax) -> SyntaxVisitorContinueKind {
                _ = counted(node.thenExpression)
                return .visitChildren
            }

            override func visit(_ node: CodeBlockItemListSyntax) -> SyntaxVisitorContinueKind {
                let first = node.first { $0.item.as(ExpressionStmtSyntax.self)?.expression.is(SwitchExprSyntax.self) == true }
                if let first { spans.append(first.endPositionBeforeTrailingTrivia..<node.endPosition) }
                return .visitChildren
            }
        }
    }
#endif
