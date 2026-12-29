#if Command
    extension Naming {
        internal struct Words {
            internal let known: Swift::Set<Swift::String>
            internal let title: Swift::String?
            internal var publication: [Swift::String] = []
            internal var local: Swift::String? = nil
        }
    }

    extension Naming.Words {
        internal func contains(_ name: Swift::String) -> Swift::Bool {
            guard !known.contains(name) else { return true }
            let folded = name.lowercased()
            return folded == title || folded == local
        }

        internal func located(at path: Swift::String) -> Self {
            let folders = path.split(separator: "/")
            guard !publication.isEmpty, let sources = folders.lastIndex(of: "Sources"),
                let target = folders.dropFirst(sources + 1).dropLast().first
            else { return self }
            var words = target.split(separator: " ").map { $0.lowercased() }
            guard words.starts(with: publication) else { return self }
            words.removeFirst(publication.count)
            if words.last == "types" { words.removeLast() }
            var located = self
            located.local = words.isEmpty ? nil : words.joined()
            return located
        }
    }

    extension Naming.Words: Swift::ExpressibleByArrayLiteral {
        internal init(arrayLiteral elements: Swift::String...) {
            self.init(known: Swift::Set(elements), title: nil)
        }
    }
#endif
