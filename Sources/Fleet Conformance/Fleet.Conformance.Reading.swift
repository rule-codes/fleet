#if Command
    import Product_Macro
    package import Path
    package import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Conformance {
        @Memberwise
        package struct Reading: Sendable {
            package var subjects: [Subject] = []
            package var shapes: [Swift.String: [Swift.String]?] = [:]
            package var extensions: [Extension] = []
            package var requirements: [Swift.String: [Swift.String]] = [:]
            package var constraints: [Swift.String: [Swift.String]] = [:]
            package var classes: [Swift.String: Swift.String] = [:]
            package var stored: [Stored] = []
            package var marked: [Swift.String: Swift.Set<Swift.String>] = [:]
            package var equated: Swift.Set<Swift.String> = []
            package var clauses: [Swift.Int] = []
            package var importsSyntax: Swift.Bool = false
            package var protocols: Swift.Set<Swift.String> = []
            package var borrowed: [Swift.String: [Swift.String]?] = [:]
            package var conformers: [Fleet.Conformance.Conformer] = []
            package var modules: [Path::Path: Swift.Set<Swift.String>] = [:]
        }
    }

    extension Fleet.Conformance.Reading {
        package mutating func borrow(from whole: Self, libraries: [(reading: Self, module: Swift.String)]) {
            for (key, shape) in whole.shapes where shapes[key] == nil && Fleet.Conformance.standard[key] == nil {
                borrowed.updateValue(shape, forKey: key)
                requirements[key] = whole.requirements[key]
                constraints[key] = whole.constraints[key]
            }
            protocols = whole.protocols
            var found: [Fleet.Conformance.Conformer] = []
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
            let asked = Swift.Set(Fleet.Conformance.Name.allCases.map(\.spelled))
            conformers = found.sorted {
                let counts = ($0.protocols.intersection(asked).count, $1.protocols.intersection(asked).count)
                return counts.0 == counts.1 ? $0.type < $1.type : counts.0 > counts.1
            }
        }
    }

    extension Fleet.Conformance.Reading {
        package init(_ text: Swift.String, file: Path::Path, traits: Swift.Set<Swift.String> = []) {
            let reader = Fleet.Conformance.Reader(file: file, traits: traits, viewMode: .sourceAccurate)
            reader.walk(Parser.parse(source: text))
            self = reader.reading
        }

        package mutating func merge(_ other: Self) {
            subjects += other.subjects
            shapes.merge(other.shapes) { first, _ in first }
            extensions += other.extensions
            requirements.merge(other.requirements) { first, _ in first }
            constraints.merge(other.constraints) { first, _ in first }
            classes.merge(other.classes) { first, _ in first }
            stored += other.stored
            marked.merge(other.marked) { $0.union($1) }
            equated.formUnion(other.equated)
            protocols.formUnion(other.protocols)
            modules.merge(other.modules) { $0.union($1) }
        }

        package var outside: Swift.Set<Swift.String> {
            resolved.reduce(into: []) { outside, subject in
                guard let root = Fleet.Conformance.path(subject.name).first, shapes[root.key] == nil else { return }
                outside.formUnion(modules[subject.file] ?? [])
            }
        }

        package var resolved: [Fleet.Conformance.Subject] {
            let names = Swift.Dictionary(stored.map { ($0.owner, $0.names) }) { $0.union($1) }
            return subjects.filter(\.inhabited).map { subject in
                var subject = subject
                subject.secret = names[subject.key].flatMap { marked[subject.key]?.intersection($0).min() }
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

        package func expression(of subject: Fleet.Conformance.Subject, module: Swift.String) -> Swift.String? {
            written(subject, module: module) { key, _ in
                guard let shape = shapes[key] ?? borrowed[key] else { return nil }
                return requirements[key]?.map(argument(meeting:)) ?? shape?.map { _ in "Swift.Int" }
            }
        }

        package func generic(
            _ question: Fleet.Conformance.Question,
            module: Swift.String
        ) -> Fleet.Conformance.Question? {
            var parameters: [Swift.String] = []
            var constraints: [Swift.String] = []
            let type = written(question.subject, module: module) { key, _ in
                guard case .some(.some(let shape)) = shapes[key] ?? borrowed[key] else { return nil }
                for (index, name) in shape.enumerated() {
                    let required = requirements[key].map { $0.dropFirst(index).prefix(1).joined() } ?? ""
                    let met = required.split(separator: "&").map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
                    let own = Swift.Set(met.map(Fleet.Conformance.key)).intersection(protocols)
                    guard own.isEmpty || !conformers.contains(where: { own.isSubset(of: $0.protocols) }) else { return nil }
                    parameters.append("\(name): " + (met.filter { !$0.isEmpty } + ["Swift.Sendable", "Swift.Hashable"]).joined(separator: " & "))
                }
                constraints += self.constraints[key] ?? []
                return shape
            }
            guard let type, !parameters.isEmpty else { return nil }
            return .init(
                subject: question.subject,
                conformance: question.conformance,
                type: type,
                generics: .init(parameters: parameters, constraints: constraints)
            )
        }

        private func written(
            _ subject: Fleet.Conformance.Subject,
            module: Swift.String,
            given arguments: (_ key: Swift.String, _ part: Swift.String) -> [Swift.String]?
        ) -> Swift.String? {
            let path = Fleet.Conformance.path(subject.name)
            var written: [Swift.String] = []
            for (part, key) in path {
                let given: [Swift.String]
                if let shape = shapes[key] ?? borrowed[key] {
                    guard shape != nil, let found = arguments(key, part) else { return nil }
                    given = found
                } else if part.contains("<") {
                    given = []
                } else {
                    given = Fleet.Conformance.standard[key] ?? []
                }
                written.append(given.isEmpty ? part : part + "<" + given.joined(separator: ", ") + ">")
            }
            let isOwn = path.first.map { shapes[$0.key] != nil && $0.key != module } == true
            return (isOwn ? "\(module)::" : "") + written.joined(separator: ".")
        }

        package func argument(meeting required: Swift.String) -> Swift.String {
            let names = required.split(separator: "&").map { Fleet.Conformance.key(Swift.String($0)) }
            if let found = names.compactMap(classNamed).first { return found }
            if names.contains("AnyObject") { return Fleet.Conformance.Probe.object }
            let own = Swift.Set(names).intersection(protocols)
            if !own.isEmpty, let conformer = conformers.first(where: { own.isSubset(of: $0.protocols) }) { return conformer.type }
            return Fleet.Conformance.argument(meeting: required)
        }

        package func classed(_ subject: Fleet.Conformance.Subject) -> Swift.Bool {
            Fleet.Conformance.path(subject.name).flatMap { requirements[$0.key] ?? [] }.contains { required in
                required.split(separator: "&").map { Fleet.Conformance.key(Swift.String($0)) }
                    .contains { $0 == "AnyObject" || classNamed($0) != nil }
            }
        }

        private func classNamed(_ name: Swift.String) -> Swift.String? {
            if let exact = classes[name] { return exact }
            return classes.keys.sorted().first { $0.hasSuffix(".\(name)") }.flatMap { classes[$0] }
        }

        package func parameters(of subject: Fleet.Conformance.Subject) -> [Swift.String]? {
            var all: [Swift.String] = []
            for (_, key) in Fleet.Conformance.path(subject.name) {
                guard let shape = shapes[key] ?? borrowed[key] else { continue }
                guard let shape else { return nil }
                all += shape
            }
            return all
        }
    }

    extension Fleet.Conformance {
        static let standard: [Swift.String: [Swift.String]] = [
            "Array": ["Swift.Int"], "ArraySlice": ["Swift.Int"], "ContiguousArray": ["Swift.Int"], "Set": ["Swift.Int"], "Optional": ["Swift.Int"],
            "Dictionary": ["Swift.Int", "Swift.Int"], "CollectionOfOne": ["Swift.Int"], "EmptyCollection": ["Swift.Int"], "Range": ["Swift.Int"],
            "ClosedRange": ["Swift.Int"],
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
            var parts: [Swift.String] = []
            var part = ""
            var raw = false
            for character in name {
                if character == "`" { raw = !raw }
                if character == ".", !raw {
                    parts.append(part)
                    part = ""
                } else if raw || !character.isWhitespace {
                    part.append(character)
                }
            }
            return (parts + [part]).filter { !$0.isEmpty }
        }

        static func path(_ name: Swift.String) -> [(part: Swift.String, key: Swift.String)] {
            var outer: [Swift.String] = []
            return parts(name).map { part in
                outer.append(part)
                return (part, key(outer.joined(separator: ".")))
            }
        }

        static func unspecialized(_ type: Swift.String) -> Swift.String {
            var depth = 0
            return type.filter { character in
                if character == "<" { depth &+= 1 }
                defer { if character == ">", depth > 0 { depth -= 1 } }
                return depth == 0
            }
        }
    }
#endif
