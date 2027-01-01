#if Command
    internal import Product_Macro
    package import Fleet

    extension Fleet {
        @Memberwise
        package struct Standard: Hashable {
            package let document: Swift.String
            @Default([])
            package let shown: [Shown]
            @Default([])
            package let omissions: [Omission]
        }
    }

    extension Fleet.Standard {
        package var place: Swift.String {
            "https://www.rfc-editor.org/rfc/\(document.lowercased().filter { $0 != " " }).txt"
        }

        package var asksSentences: Swift.Bool {
            (shown.flatMap(\.clauses) + omissions.flatMap(\.clauses)).contains { id in
                if case .sentence = id { true } else { false }
            }
        }

        package func clauses(in text: Swift.String) -> [Clause] {
            let document = Text(text)
            return asksSentences ? document.clauses + document.sentences : document.clauses
        }
    }
#endif
