#if Command
    internal import Package_Manager_Syntax
    public import SwiftSyntax

    public struct ManifestDefaultTraitVisitor {
        public let defaults: [(position: AbsolutePosition, traits: Swift::Set<Swift::String>?)]

        public init(tree: some SyntaxProtocol) {
            defaults = Package.Manifest.Call.all(in: tree).compactMap { call in
                guard call.factory == "default", call.argument("enabledTraits") != nil else { return nil }
                return (call.syntax.positionAfterSkippingLeadingTrivia, Self.literals(call.elements("enabledTraits")))
            }
        }
    }

    extension ManifestDefaultTraitVisitor {

        private static func literals(_ elements: [ExprSyntax]?) -> Swift::Set<Swift::String>? {
            guard let elements else { return nil }
            let texts = elements.compactMap(Package.Manifest.Call.text)
            return texts.count == elements.count ? Swift::Set(texts) : nil
        }
    }

    extension ManifestDefaultTraitVisitor: Swift.Sendable {}
#endif
