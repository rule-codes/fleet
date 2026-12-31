#if Command
    internal import Fleet

    extension Fleet.Standard.Text {
        struct Body {
            private var closed: [[Swift.Substring]] = []
            private var open: [Swift.Substring] = []
            private var isTorn = false
        }
    }

    extension Fleet.Standard.Text.Body {
        var paragraphs: [[Swift.Substring]] { open.isEmpty ? closed : closed + [open] }

        mutating func add(_ line: Swift.Substring) {
            guard line.contains(where: { !$0.isWhitespace }) else {
                if !isTorn, !open.isEmpty {
                    closed.append(open)
                    open = []
                }
                return
            }
            open.append(line)
            isTorn = false
        }

        mutating func interrupt() {
            let read = paragraphs
            guard let last = read.last, let end = last.last?.last(where: { !$0.isWhitespace }), !".:?!".contains(end) else { return }
            closed = read.dropLast()
            open = last
            isTorn = true
        }
    }
#endif
