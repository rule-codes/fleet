#if Command
    extension Idiom.Copy {
        struct Conversion {
            let table: Swift::String
            let value: Swift::String?
            let lacks: Swift::Bool
        }
    }

    extension Idiom.Copy.Conversion {
        func isAnswered(by other: Self) -> Swift::Bool {
            guard let value, let answer = other.value else { return false }
            return table == other.table && value == answer
        }
    }
#endif
