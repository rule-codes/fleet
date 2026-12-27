#if Command
    internal import Git
    package import Rule
    package import Rule_Coverage
    package import Rule_Reason
    internal import SwiftParser
    internal import SwiftSyntax

    extension Rule.Break {
        package struct Unrun: Sendable, Hashable {
            package let region: Rule.Coverage.Region
            package let text: Swift.String
            package let place: Rule.Reason.Place
        }
    }

    extension Rule.Break.Unrun {
        package static func outermost(_ regions: [Rule.Coverage.Region], in sources: [Swift.String: Swift.String]) -> [Self] {
            let shown = Rule.Coverage.Region.outermost(regions)
            let trees = Swift.Dictionary(grouping: shown, by: \.file.description).keys.reduce(into: [:]) { trees, file in
                trees[file] = sources[file].map { Parser.parse(source: $0) }
            }
            return shown.compactMap { region in
                let file = region.file.description
                guard let source = sources[file], let tree = trees[file] else { return nil }
                return .init(region: region, text: region.text(in: source), place: place(of: region, in: tree))
            }
        }

        private static func place(of region: Rule.Coverage.Region, in tree: SourceFileSyntax) -> Rule.Reason.Place {
            let converter = SourceLocationConverter(fileName: region.file.description, tree: tree)
            let start = converter.position(ofLine: region.start.line, column: region.start.column)
            let end = converter.position(ofLine: region.end.line, column: region.end.column)
            let declaration = tree.token(at: start).flatMap { Rule.Break.Declaration(holding: $0) }
            let tokens = (declaration?.node ?? Syntax(tree)).tokens(viewMode: .sourceAccurate)
            let before = tokens.count { $0.positionAfterSkippingLeadingTrivia < start }
            let within = tokens.count { $0.positionAfterSkippingLeadingTrivia >= start && $0.positionAfterSkippingLeadingTrivia < end }
            return .init(
                [region.file.description, declaration?.title ?? "", "unrun"],
                code: [region.file.description, declaration?.title ?? "", tokens.map(\.text).joined(separator: " "), "\(before)", "\(within)"]
            )
        }
    }
#endif
