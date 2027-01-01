#if Command
    internal import Fleet

    extension Fleet.Rename.Map {
        package struct Nest: Sendable, Hashable {
            package var call: Swift.String
            package var labels: [Swift.String]
        }
    }

    extension Fleet.Rename.Map.Nest {
        package init?(parsing text: Swift.String) {
            let halves = text.split(separator: "(", maxSplits: 1, omittingEmptySubsequences: false)
            guard halves.count == 2, let call = halves.first, let rest = halves.last, rest.hasSuffix(")") else { return nil }
            let labels = rest.dropLast().split(separator: ",", omittingEmptySubsequences: false).map { Swift.String($0.filter { !$0.isWhitespace }) }
            guard !call.isEmpty, !labels.contains("") else { return nil }
            self.init(call: Swift.String(call.filter { !$0.isWhitespace }), labels: labels)
        }
    }
#endif
