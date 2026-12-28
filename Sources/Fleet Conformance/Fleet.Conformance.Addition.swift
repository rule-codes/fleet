#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Conformance {
        @Memberwise
        package struct Addition: Sendable, Hashable {
            package let subject: Subject
            package let conformance: Name
            package let parameters: [Swift.String]
        }
    }

    extension Fleet.Conformance.Addition {
        package var line: Swift.String {
            let name = "Swift.\(conformance.spelled)"
            let clause = parameters.isEmpty ? "" : " where " + parameters.map { "\($0): \(name)" }.joined(separator: ", ")
            return "extension \(subject.name): \(name)\(clause) {}"
        }

        package static func appended(_ additions: [Self], to text: Swift.String) -> (text: Swift.String, lines: [Swift.Int: Self]) {
            guard let file = additions.first?.subject.file else { return (text, [:]) }
            let clauses = Fleet.Conformance.Reading(text, file: file).clauses
            let bytes = Swift.Array(text.utf8)
            var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(Swift.String.init)
            if lines.last?.isEmpty == true { lines = lines.dropLast() }
            let groups = Swift.Dictionary(grouping: additions) { addition -> Swift.Int? in
                guard let clause = clauses.enumerated().first(where: { $0.offset == addition.subject.clause }) else { return nil }
                return bytes.prefix(Swift.max(clause.element, 0)).count { $0 == Swift.UInt8(ascii: "\n") }
            }
            var written: [Swift.String] = []
            var placed: [Swift.Int: Self] = [:]
            func write(_ group: [Self], indentation: Swift.String) {
                written.append("")
                for addition in group {
                    if let nested = addition.subject.nested { written.append("\(indentation)#if \(nested)") }
                    written.append(indentation + (addition.subject.nested == nil ? "" : "    ") + addition.line)
                    placed[written.count] = addition
                    if addition.subject.nested != nil { written.append("\(indentation)#endif") }
                }
            }
            for (index, line) in lines.enumerated() {
                if let group = groups[index] {
                    write(group, indentation: written.reduce("") { $1.allSatisfy(\.isWhitespace) ? $0 : Swift.String($1.prefix(while: \.isWhitespace)) })
                }
                written.append(line)
            }
            if let group = groups[nil] { write(group, indentation: "") }
            return (written.joined(separator: "\n") + "\n", placed)
        }
    }
#endif
