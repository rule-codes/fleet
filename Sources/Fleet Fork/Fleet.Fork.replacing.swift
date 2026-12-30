#if Command
    internal import Fleet

    extension Fleet.Fork {
        static func replacing(_ part: Swift.String, in text: Swift.String, with other: Swift.String) -> Swift.String {
            guard !part.isEmpty else { return text }
            var result = ""
            var rest = text[...]
            while let range = rest.firstRange(of: part) {
                result += rest[..<range.lowerBound]
                result += other
                rest = rest[range.upperBound...]
            }
            return result + rest
        }
    }
#endif
