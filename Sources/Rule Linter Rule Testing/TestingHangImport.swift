#if Command
    internal import Lint
    internal import Package
    internal import Lint_Place
    internal import Lint_Rule_Scope
    internal import SwiftSyntax

    internal struct TestingHangImport {
        let isWritten: Swift::Bool

        init(in tree: SourceFileSyntax) {
            isWritten = Lint.Syntax.contains(ImportDeclSyntax.self, in: tree, where: { $0.path.first?.name.text == Self.module })
        }
    }

    extension TestingHangImport {
        static let product: Package::Package.Product.Name = .init(_unchecked: "Standard Library Extensions Test Support")
        static let module: Swift::String = "Standard_Library_Extensions_Test_Support"

        func added(to tree: SourceFileSyntax) -> Swift::String? {
            let text = tree.description
            guard !isWritten else { return text }
            let testing = Lint.Syntax.collect(ImportDeclSyntax.self, in: tree, where: { $0.path.first?.name.text == "Testing" })
            guard let position = testing.first?.positionAfterSkippingLeadingTrivia.utf8Offset else { return nil }
            let index = text.utf8.index(text.startIndex, offsetBy: position)
            let indent = text[..<index].reversed().prefix { $0 == " " || $0 == "\t" }
            return "\(text[..<index])import \(Self.module)\n\(Swift::String(indent.reversed()))\(text[index...])"
        }
    }
#endif
