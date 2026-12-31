#if Command
    internal import Package_Manager_Syntax
    internal import SwiftSyntax

    extension Manifest.Traits.Visitor {
        static func name(_ expression: ExprSyntax) -> Swift::String? {
            if let member = expression.as(MemberAccessExprSyntax.self), member.base == nil, member.declName.baseName.text == "defaults" {
                return "default"
            }
            guard let call = Package.Manifest.Call(expression) else { return Package.Manifest.Call.text(expression) }
            return call.factory == "trait" ? call.text("name") : nil
        }
    }
#endif
