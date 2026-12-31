#if Command
    internal import Package_Manager_Syntax
    internal import SwiftSyntax

    extension Manifest.Traits {
        internal struct Visitor {
            private(set) var declarations: [Declaration] = []

            init(tree: some SyntaxProtocol) {
                for call in Package.Manifest.Call.all(in: tree) {
                    read(call)
                }
            }

            private mutating func read(_ call: Package.Manifest.Call) {
                guard call.factory == "package", let address = call.address, let last = call.syntax.arguments.last else { return }
                var list: List?
                if let array = call.argument("traits")?.as(ArrayExprSyntax.self) {
                    let elements = array.elements.compactMap { element -> Element? in
                        guard let name = Self.name(element.expression) else { return nil }
                        return Element(name: name, text: element.expression.trimmedDescription)
                    }
                    guard elements.count == array.elements.count else { return }
                    list = List(
                        start: array.positionAfterSkippingLeadingTrivia.utf8Offset,
                        end: array.endPositionBeforeTrailingTrivia.utf8Offset,
                        elements: elements
                    )
                } else if call.argument("traits") != nil {
                    return
                }
                declarations.append(
                    .init(identity: address.identity, end: last.expression.endPositionBeforeTrailingTrivia.utf8Offset, traits: list)
                )
            }
        }
    }
#endif
