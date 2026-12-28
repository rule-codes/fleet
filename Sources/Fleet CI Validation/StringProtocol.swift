#if Command
    import Fleet

    import struct Swift.String

    extension StringProtocol {
        internal var trimmedWhitespace: String {
            var text = Substring(self)
            while let first = text.first, first.isWhitespace {
                text = text.dropFirst()
            }
            while let last = text.last, last.isWhitespace {
                text = text.dropLast()
            }
            return String(text)
        }

        internal var directoryPortion: String {
            split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")
        }

        internal var headingLevel: Int? {
            let marks = prefix { $0 == "#" }
            let title = dropFirst(marks.count)
            guard (1...6).contains(marks.count), title.first?.isWhitespace == true else { return nil }
            return title.contains { !$0.isWhitespace } ? marks.count : nil
        }
    }
#endif
