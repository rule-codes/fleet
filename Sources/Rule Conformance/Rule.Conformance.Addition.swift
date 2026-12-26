#if Command
    import Product_Macro
    package import Rule

    extension Rule.Conformance {
        @Memberwise
        package struct Addition: Sendable, Hashable {
            package let subject: Subject
            package let conformance: Name
            package let parameters: [Swift.String]
        }
    }

    extension Rule.Conformance.Addition {
        package var line: Swift.String {
            let name = "Swift.\(conformance.spelled)"
            let clause = parameters.isEmpty ? "" : " where " + parameters.map { "\($0): \(name)" }.joined(separator: ", ")
            return "extension \(subject.name): \(name)\(clause) {}"
        }

        package static func appended(_ additions: [Self], to text: Swift.String) -> (text: Swift.String, lines: [Swift.Int: Self]) {
            guard let file = additions.first?.subject.file else { return (text, [:]) }
            let clauses = Rule.Conformance.Reading(text, file: file).clauses
            let bytes = Swift.Array(text.utf8)
            var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(Swift.String.init)
            if lines.last?.isEmpty == true { lines.removeLast() }
            let groups = Swift.Dictionary(grouping: additions) { addition in
                guard let clause = addition.subject.clause, clauses.indices.contains(clause) else { return lines.count }
                return bytes[..<clauses[clause]].count { $0 == Swift.UInt8(ascii: "\n") }
            }
            var written: [Swift.String] = []
            var placed: [Swift.Int: Self] = [:]
            for index in 0...lines.count {
                if let group = groups[index] {
                    let last = written.last { !$0.allSatisfy(\.isWhitespace) } ?? ""
                    let indentation = index == lines.count ? "" : Swift.String(last.prefix(while: \.isWhitespace))
                    written.append("")
                    for addition in group {
                        if let nested = addition.subject.nested { written.append("\(indentation)#if \(nested)") }
                        written.append(indentation + (addition.subject.nested == nil ? "" : "    ") + addition.line)
                        placed[written.count] = addition
                        if addition.subject.nested != nil { written.append("\(indentation)#endif") }
                    }
                }
                if index < lines.count { written.append(lines[index]) }
            }
            return (written.joined(separator: "\n") + "\n", placed)
        }
    }
#endif
