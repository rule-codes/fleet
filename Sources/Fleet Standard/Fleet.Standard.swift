#if Command
    internal import Product_Macro
    package import Fleet

    extension Fleet {
        @Memberwise
        package struct Standard: Hashable {
            package let document: Document
            @Default([])
            package let shown: [Shown]
            @Default([])
            package let omissions: [Omission]
        }
    }

    extension Fleet.Standard {
        package var asksSentences: Swift.Bool {
            (shown.flatMap(\.clauses) + omissions.flatMap(\.clauses)).contains { id in
                if case .sentence = id { true } else { false }
            }
        }

        package func contents(of text: Swift.String) -> Contents { document.contents(text, sentences: asksSentences) }
    }
#endif
