#if Command
    import Test_Apple_Stream
    import SwiftSyntax
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Test.Declared {
        final class Reader: SyntaxVisitor {
            private let file: Swift.String
            private let converter: SourceLocationConverter
            private(set) var found: [Fleet.Application.Test.Declared] = []

            init(file: Swift.String, tree: SourceFileSyntax) {
                self.file = file
                converter = SourceLocationConverter(fileName: file, tree: tree)
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
                let test = node.attributes.lazy.compactMap { $0.as(AttributeSyntax.self) }.first { attribute in
                    ["Test", "Testing.Test", "Testing::Test"].contains(attribute.attributeName.trimmedDescription)
                }
                if let test {
                    let line = converter.location(for: test.positionAfterSkippingLeadingTrivia).line
                    found.append(.init(name: node.name.text, place: .init(source: file, line: line)))
                }
                return .visitChildren
            }
        }
    }
#endif
