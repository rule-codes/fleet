#if Command
    internal import Fleet

    extension Fleet.Composition.Log {
        package static func quoted(_ text: Swift.String) -> Swift.String {
            let last = plain(text).split(separator: "\n").filter { !$0.allSatisfy(\.isWhitespace) }.suffix(15)
            return last.isEmpty ? "it wrote nothing" : "its output ends:\n" + last.joined(separator: "\n")
        }
    }
#endif
