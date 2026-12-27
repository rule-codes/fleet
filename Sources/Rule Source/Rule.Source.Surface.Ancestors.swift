#if Command
    internal import Rule
    internal import SwiftSyntax

    extension Rule.Source.Surface {
        struct Ancestors: Swift.Sequence, Swift.IteratorProtocol {
            var following: Syntax?
        }
    }

    extension Rule.Source.Surface.Ancestors {
        mutating func next() -> Syntax? {
            let node = following
            following = node?.parent
            return node
        }

        func first<Value>(_ read: (Syntax) -> Value?) -> Value? {
            for node in self {
                if let value = read(node) { return value }
            }
            return nil
        }
    }
#endif
