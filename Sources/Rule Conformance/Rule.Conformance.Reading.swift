#if Command
    import Product_Macro
    package import Path
    package import Rule
    import SwiftParser
    import SwiftSyntax

    extension Rule.Conformance {
        @Memberwise
        package struct Reading: Sendable {
            package var subjects: [Subject] = []
            package var shapes: [Swift.String: [Swift.String]?] = [:]
            package var extensions: [Extension] = []
            package var requirements: [Swift.String: [Swift.String]] = [:]
            package var classes: [Swift.String: Swift.String] = [:]
            package var stored: [Stored] = []
            package var marked: [Swift.String: Swift.Set<Swift.String>] = [:]
            package var equated: Swift.Set<Swift.String> = []
            package var clauses: [Swift.Int] = []
            package var importsSyntax: Swift.Bool = false
            package var protocols: Swift.Set<Swift.String> = []
            package var borrowed: [Swift.String: [Swift.String]?] = [:]
            package var conformers: [Rule.Conformance.Conformer] = []
        }
    }

    extension Rule.Conformance.Reading {
        package mutating func borrow(from whole: Self, libraries: [(reading: Self, module: Swift.String)]) {
            for (key, shape) in whole.shapes where shapes[key] == nil && Rule.Conformance.standard[key] == nil {
                borrowed.updateValue(shape, forKey: key)
                if requirements[key] == nil { requirements[key] = whole.requirements[key] }
            }
            protocols = whole.protocols
            var found: [Rule.Conformance.Conformer] = []
            let extended = Swift.Dictionary(whole.extensions.map { ($0.type, $0.protocols) }) { $0.union($1) }
            for library in libraries {
                for subject in library.reading.resolved
                where subject.condition == nil && subject.clause == nil && library.reading.parameters(of: subject) == [] {
                    let declared = subject.declared.union(extended[subject.key] ?? [])
                    guard !declared.isDisjoint(with: protocols), let type = library.reading.expression(of: subject, module: library.module)
                    else { continue }
                    found.append(.init(type: type, protocols: declared))
                }
            }
            let asked = Swift.Set(Rule.Conformance.Name.allCases.map(\.spelled))
            conformers = found.sorted {
                let counts = ($0.protocols.intersection(asked).count, $1.protocols.intersection(asked).count)
                return counts.0 == counts.1 ? $0.type < $1.type : counts.0 > counts.1
            }
        }
    }

    extension Rule.Conformance.Reading {
        package init(_ text: Swift.String, file: Path::Path) {
            let reader = Rule.Conformance.Reader(file: file, viewMode: .sourceAccurate)
            reader.walk(Parser.parse(source: text))
            self = reader.reading
        }

        package mutating func merge(_ other: Self) {
            subjects += other.subjects
            shapes.merge(other.shapes) { first, _ in first }
            extensions += other.extensions
            requirements.merge(other.requirements) { first, _ in first }
            classes.merge(other.classes) { first, _ in first }
            stored += other.stored
            marked.merge(other.marked) { $0.union($1) }
            equated.formUnion(other.equated)
            protocols.formUnion(other.protocols)
        }

        package var resolved: [Rule.Conformance.Subject] {
            let names = Swift.Dictionary(stored.map { ($0.owner, $0.names) }) { $0.union($1) }
            return subjects.filter(\.inhabited).map { subject in
                var subject = subject
                subject.secret = marked[subject.key]?.intersection(names[subject.key] ?? []).min()
                for written in extensions where written.type == subject.key {
                    subject.declared.formUnion(written.protocols)
                    if written.sendableWritten {
                        subject.sendableWritten = true
                        subject.written.append(written.written)
                    }
                }
                return subject
            }
        }

        package func expression(of subject: Rule.Conformance.Subject, module: Swift.String) -> Swift.String? {
            let parts = Rule.Conformance.parts(subject.name)
            var written: [Swift.String] = []
            for (index, part) in parts.enumerated() {
                let key = Rule.Conformance.key(parts[...index].joined(separator: "."))
                let given: [Swift.String]
                if let shape = shapes[key] ?? borrowed[key] {
                    guard let shape else { return nil }
                    given = requirements[key]?.map(argument(meeting:)) ?? shape.map { _ in "Swift.Int" }
                } else if part.contains("<") {
                    given = []
                } else {
                    given = (Rule.Conformance.standard[key] ?? 0) > 0 ? Swift.Array(repeating: "Swift.Int", count: Rule.Conformance.standard[key] ?? 0) : []
                }
                written.append(given.isEmpty ? part : part + "<" + given.joined(separator: ", ") + ">")
            }
            let first = parts.first.map(Rule.Conformance.key) ?? ""
            let qualified = shapes[first] != nil && first != module ? "\(module)::" : ""
            return qualified + written.joined(separator: ".")
        }

        package func argument(meeting required: Swift.String) -> Swift.String {
            let names = required.split(separator: "&").map { Rule.Conformance.key(Swift.String($0)) }
            if let found = names.compactMap(classNamed).first { return found }
            if names.contains("AnyObject") { return Rule.Conformance.Probe.object }
            let own = Swift.Set(names).intersection(protocols)
            if !own.isEmpty, let conformer = conformers.first(where: { own.isSubset(of: $0.protocols) }) { return conformer.type }
            return Rule.Conformance.argument(meeting: required)
        }

        package func classed(_ subject: Rule.Conformance.Subject) -> Swift.Bool {
            let parts = Rule.Conformance.parts(subject.name)
            return parts.indices.contains { index in
                let key = Rule.Conformance.key(parts[...index].joined(separator: "."))
                return (requirements[key] ?? []).contains { required in
                    required.split(separator: "&").map { Rule.Conformance.key(Swift.String($0)) }
                        .contains { $0 == "AnyObject" || classNamed($0) != nil }
                }
            }
        }

        private func classNamed(_ name: Swift.String) -> Swift.String? {
            if let exact = classes[name] { return exact }
            return classes.keys.sorted().first { $0.hasSuffix(".\(name)") }.flatMap { classes[$0] }
        }

        package func parameters(of subject: Rule.Conformance.Subject) -> [Swift.String]? {
            var all: [Swift.String] = []
            let parts = Rule.Conformance.parts(subject.name)
            for index in parts.indices {
                let key = Rule.Conformance.key(parts[...index].joined(separator: "."))
                guard let shape = shapes[key] ?? borrowed[key] else { continue }
                guard let shape else { return nil }
                all += shape
            }
            return all
        }
    }

    extension Rule.Conformance {
        static let standard: [Swift.String: Swift.Int] = [
            "Array": 1, "ArraySlice": 1, "ContiguousArray": 1, "Set": 1, "Optional": 1, "Dictionary": 2,
            "CollectionOfOne": 1, "EmptyCollection": 1, "Range": 1, "ClosedRange": 1,
        ]

        static func argument(meeting required: Swift.String) -> Swift.String {
            let names = required.split(separator: "&").map { key(Swift.String($0)) }
            if names.contains("Error") { return "Swift.Never" }
            if names.contains(where: { $0.contains("FloatingPoint") }) { return "Swift.Double" }
            if let found = names.compactMap({ standardArguments[$0] }).first { return found }
            return "Swift.Int"
        }

        static let standardArguments: [Swift.String: Swift.String] = [
            "StringProtocol": "Swift.String", "UnsignedInteger": "Swift.UInt",
            "Sequence": "Swift.Array<Swift.Int>", "Collection": "Swift.Array<Swift.Int>",
            "BidirectionalCollection": "Swift.Array<Swift.Int>", "RandomAccessCollection": "Swift.Array<Swift.Int>",
            "MutableCollection": "Swift.Array<Swift.Int>", "RangeReplaceableCollection": "Swift.Array<Swift.Int>",
            "Clock": "Swift.ContinuousClock", "InstantProtocol": "Swift.ContinuousClock.Instant",
        ]

        static func parts(_ name: Swift.String) -> [Swift.String] {
            var parts: [Swift.String] = [""]
            var raw = false
            for character in name {
                if character == "`" { raw.toggle() }
                if character == ".", !raw {
                    parts.append("")
                } else if raw || !character.isWhitespace {
                    parts[parts.endIndex - 1].append(character)
                }
            }
            return parts.filter { !$0.isEmpty }
        }
    }
#endif
