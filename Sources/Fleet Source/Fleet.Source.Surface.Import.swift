#if Command
    internal import Product_Macro
    internal import Fleet
    internal import SwiftSyntax

    extension Fleet.Source.Surface {
        @Memberwise
        struct Import {
            let module: Swift.String
            let node: Syntax
        }
    }
#endif
