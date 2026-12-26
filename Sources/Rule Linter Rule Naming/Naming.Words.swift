#if Command
    extension Naming {
        internal struct Words {
            internal let known: Swift::Set<Swift::String>
            internal let title: Swift::String?
        }
    }

    extension Naming.Words {
        internal func contains(_ name: Swift::String) -> Swift::Bool {
            known.contains(name) || name.lowercased() == title
        }
    }

    extension Naming.Words: Swift::ExpressibleByArrayLiteral {
        internal init(arrayLiteral elements: Swift::String...) {
            self.init(known: Swift::Set(elements), title: nil)
        }
    }
#endif
