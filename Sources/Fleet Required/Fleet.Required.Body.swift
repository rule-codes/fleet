#if Command
    internal import Byte
    package import NIST_FIPS_180
    internal import Fleet
    import SwiftSyntax

    extension Fleet.Required {
        package struct Body: Hashable, Sendable {
            package let tokens: Swift.String

            init?(_ block: CodeBlockSyntax) {
                var kept: [Swift.String] = []
                var comma: Swift.String?
                for token in block.statements.tokens(viewMode: .sourceAccurate) {
                    if let comma, ![.rightParen, .rightSquare].contains(token.tokenKind) { kept.append(comma) }
                    comma = token.tokenKind == .comma ? token.text : nil
                    if comma == nil { kept.append(token.text) }
                }
                if let comma { kept.append(comma) }
                tokens = kept.joined(separator: " ")
                guard tokens.count >= Self.least else { return nil }
            }
        }
    }

    extension Fleet.Required.Body {
        package var digest: NIST.FIPS.`180`.Digest { NIST.FIPS.`180`.SHA256.digest(tokens.utf8.map(Byte.init(_:))) }
    }

    extension Fleet.Required.Body {

        package static let least = 40
    }
#endif
