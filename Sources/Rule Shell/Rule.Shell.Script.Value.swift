#if Command && !os(Windows)
    import Rule

    extension Rule.Shell.Script {
        struct Value {
            let texts: [Swift.String]
            let isList: Swift.Bool
        }
    }

    extension Rule.Shell.Script.Value {
        private static let bound = 200
        private static let length = 4_096

        init(_ text: Swift.String) { self.init(texts: [text], isList: false) }

        func joined(_ other: Self, _ join: (Swift.String, Swift.String) -> Swift.String) -> Self? {
            guard !isList, !other.isList else { return nil }
            let texts = self.texts.flatMap { left in other.texts.map { join(left, $0) } }.prefix(Self.bound)
            return texts.allSatisfy { $0.utf8.count <= Self.length } ? Self(texts: Swift.Array(texts), isList: false) : nil
        }

        func mapped(_ change: (Swift.String) -> Swift.String) -> Self { Self(texts: texts.map(change), isList: isList) }

        static func path(_ left: Swift.String, _ right: Swift.String) -> Swift.String {
            right.hasPrefix("/") || left.isEmpty ? right : left.hasSuffix("/") ? left + right : left + "/" + right
        }
    }
#endif
