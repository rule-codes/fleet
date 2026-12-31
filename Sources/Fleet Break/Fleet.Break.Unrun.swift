#if Command
    package import Source
    package import Source_Identity
    internal import Git
    package import Fleet
    package import Fleet_Coverage
    internal import SwiftParser
    internal import SwiftSyntax

    extension Fleet.Break {
        package struct Unrun: Sendable, Hashable {
            package let region: Fleet.Coverage.Region
            package let text: Swift.String
            package let place: Source::Source.Identity
        }
    }

    extension Fleet.Break.Unrun {
        package static func outermost(_ regions: [Fleet.Coverage.Region], in sources: [Swift.String: Swift.String]) -> [Self] {
            let shown = Fleet.Coverage.Region.outermost(regions)
            let trees = Swift.Dictionary(grouping: shown, by: \.file.description).keys.reduce(into: [:]) { trees, file in
                trees[file] = sources[file].map { Parser.parse(source: $0) }
            }
            return shown.compactMap { region in
                let file = region.file.description
                guard let source = sources[file], let tree = trees[file] else { return nil }
                return .init(region: region, text: region.text(in: source), place: place(of: region, in: tree))
            }
        }

        private static func place(of region: Fleet.Coverage.Region, in tree: SourceFileSyntax) -> Source::Source.Identity {
            let converter = SourceLocationConverter(fileName: region.file.description, tree: tree)
            let start = converter.position(ofLine: region.start.line, column: region.start.column)
            let end = converter.position(ofLine: region.end.line, column: region.end.column)
            let declaration = tree.token(at: start).flatMap { Fleet.Break.Declaration(holding: $0) }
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
