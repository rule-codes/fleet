#if Command
    internal import Fleet

    extension Fleet.Standard.Text {
        struct Body {
            private(set) var paragraphs: [[Swift.Substring]] = []
            private var isClosed = true
            private var isTorn = false
        }
    }

    extension Fleet.Standard.Text.Body {
        mutating func add(_ line: Swift.Substring) {
            guard line.contains(where: { !$0.isWhitespace }) else {
                if !isTorn { isClosed = true }
                return
            }
            if isClosed || paragraphs.isEmpty { paragraphs.append([]) }
            paragraphs = paragraphs.dropLast() + [(paragraphs.last ?? []) + [line]]
            isClosed = false
            isTorn = false
        }

        mutating func interrupt() {
            guard let end = paragraphs.last?.last?.last(where: { !$0.isWhitespace }), !".:?!".contains(end) else { return }
            isTorn = true
            isClosed = false
        }
    }
#endif
