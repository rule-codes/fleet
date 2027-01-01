#if Command
    internal import Byte
    package import Lint
    package import Lint_Place
    internal import Rule
    internal import Path
    import Product_Macro
    package import Fleet
    internal import SwiftParser
    internal import SwiftSyntax
    internal import Fleet_Policy

    extension Fleet.Catalog {
        @Memberwise
        package struct Entry: Sendable, Equatable {
            package let id: Lint.Rule.ID
            package let severity: Diagnostic.Severity
            package let message: Swift::String?
            @Default(nil)
            package let sees: Swift::String?
            @Default(nil)
            package let wanted: Swift::String?
            @Default(nil)
            package let fix: Swift::String?
            @Default(true)
            package let applies: Swift::Bool
            package let written: Swift::Set<Fleet.Source.Kind>
            package let kinds: Swift::Set<Fleet.Source.Kind>
            package let examples: [Example]
        }
    }

    extension Fleet.Catalog.Entry {
        package init(_ configuration: Lint.Rule.Configuration, in repository: Lint.Place.Repository? = nil) {
            let rule = configuration.rule
            let severity = configuration.severity ?? rule.severity.default
            var message = rule.definition?.rule.message()
            var written: Swift::Set<Fleet.Source.Kind> = []
            var kinds: Swift::Set<Fleet.Source.Kind> = []
            var examples: [Fleet.Catalog.Example] = []
            let missed = Swift::Set(rule.definition?.examples.filter(\.isMissed).map(\.source) ?? [])
            let flagged = Swift::Set(rule.controls.filter { $0.expectation.count > 0 }.map(\.source))
            for control in rule.controls where control.applicability.isApplicable {
                let found = Self.observe(control, at: control.path, with: rule, severity: severity)
                guard control.expectation.count > 0 else {
                    if found.findings.isEmpty, found.applicability.isApplicable, !missed.contains(control.source) {
                        examples.append(.init(control))
                    }
                    continue
                }
                guard let first = found.findings.first else { continue }
                message = message ?? first.message
                let own = Fleet.Catalog.kind(of: control.path)
                written.insert(own)
                let others = Fleet.Source.Kind.allCases.filter { kind in
                    guard kind != own, !kinds.contains(kind), let path = Fleet.Catalog.relocating(control.path, to: kind) else { return false }
                    let moved = Self.observe(control, at: path, with: rule, severity: severity)
                    return !moved.findings.isEmpty && moved.applicability.isApplicable
                }
                kinds.formUnion([own] + others)
            }
            let rank = { (example: Fleet.Catalog.Example) -> Swift::Int in
                (flagged.contains(example.source) ? 4 : 0) + (example.facts.isEmpty ? 0 : 2)
                    + (written.isEmpty || written.contains(example.kind) ? 0 : 1)
            }
            examples = examples.enumerated()
                .sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }
                .map(\.element)
            if written.isEmpty {
                written = Swift::Set(examples.map(\.kind))
                kinds = written
            }
            self.init(
                id: rule.id,
                severity: severity,
                message: message,
                sees: rule.definition?.rule.check.sees,
                applies: Self.applies(rule, in: repository),
                written: written,
                kinds: kinds,
                examples: examples
            )
        }

        package init?(wanted definition: Lint.Definition, in repository: Lint.Place.Repository? = nil) {
            let issue: Swift::String
            switch definition.rule.check {
            case .wanted(let asked): issue = asked
            case .detector, .none: return nil
            }
            let placed = Lint.Definition(
                Rule(
                    definition.rule.id,
                    statement: definition.rule.statement,
                    reason: definition.rule.reason,
                    basis: definition.rule.basis,
                    fix: definition.rule.fix,
                    cases: definition.rule.cases,
                    check: .none(why: issue)
                ),
                applies: definition.applies,
                examples: definition.examples
            )
            let rule = Lint.Rule(placed) { _ in [] }
            let severity = rule.severity.default
            let kinds = Swift::Set(
                Fleet.Source.Kind.allCases.filter { kind in
                    rule.controls.contains { control in
                        Fleet.Catalog.relocating(control.path, to: kind)
                            .map { Self.observe(control, at: $0, with: rule, severity: severity).applicability.isApplicable } == true
                    }
                }
            )
            let breaches = rule.controls.filter { $0.expectation.count > 0 }.map { Fleet.Catalog.kind(of: $0.path) }
            self.init(
                id: rule.id,
                severity: severity,
                message: definition.rule.statement,
                wanted: issue,
                fix: definition.rule.fix,
                applies: rule.controls.isEmpty || Self.applies(rule, in: repository),
                written: Swift::Set(breaches).intersection(kinds),
                kinds: rule.controls.isEmpty ? Swift::Set(Fleet.Source.Kind.allCases) : kinds,
                examples: rule.controls.filter { $0.expectation.count == 0 && $0.applicability.isApplicable }.map(Fleet.Catalog.Example.init)
            )
        }

        private static func applies(_ rule: Lint.Rule, in repository: Lint.Place.Repository?) -> Swift::Bool {
            let controls = rule.controls.filter { $0.applicability.isApplicable }
            guard rule.definition != nil, let repository else { return !controls.isEmpty }
            let title: Path::Path = "Sources/\(repository.words.joined(separator: " "))/Title.swift"
            return controls.contains { control in
                [control.path, title].contains { path in
                    Self.observe(control, at: path, in: repository, with: rule, severity: rule.severity.default).applicability.isApplicable
                }
            }
        }

        private static func observe(
            _ control: Lint.Rule.Control,
            at path: Path::Path,
            in repository: Lint.Place.Repository? = nil,
            with rule: Lint.Rule,
            severity: Diagnostic.Severity
        ) -> Lint.Rule.Observation {
            let placed = Lint.Rule.Control(
                id: control.id,
                source: control.source,
                path: path,
                expectation: control.expectation,
                applicability: control.applicability,
                license: control.license,
                files: control.files,
                documents: control.documents,
                packages: control.packages,
                repository: repository ?? control.repository
            )
            var manager = Source.Manager()
            let registered = manager.register(
                fileID: path.portable,
                filePath: path,
                content: [Byte](utf8: control.source)
            )
            let tree = Parser.parse(source: control.source)
            let parsed = Lint.Source.Parsed(
                file: registered,
                path: path,
                tree: tree,
                converter: SourceLocationConverter(fileName: path.portable, tree: tree),
                types: Lint.Brand.types(in: tree),
                index: placed.index(tree: tree) { Parser.parse(source: $0) }
            )
            return rule.observe(parsed, severity)
        }
    }

    extension Fleet.Catalog.Entry {
        package var citation: Swift::String? { parts?.citation }

        package var statement: Swift::String? {
            guard let message else { return nil }
            return Self.sentence(parts?.description ?? message)
        }

        package var waiting: [Swift::String] {
            guard let wanted else { return [] }
            return ["- \(id.underlying): \(message ?? "not stated")"] + (fix.map { ["  Fix: \($0)"] } ?? []) + ["  Check wanted: \(wanted)"]
        }

        package var brief: Swift::String {
            let said = (statement ?? "not stated").split(whereSeparator: \.isWhitespace).joined(separator: " ")
            return "\(id.underlying) (\(severity)): \(said)"
        }

        private var parts: (citation: Swift::String?, description: Swift::String)? {
            guard let message, message.hasPrefix("["), let close = message.firstIndex(of: "]") else { return nil }
            let tail = message[close...].dropFirst()
            guard let colon = tail.firstRange(of: ": ") else { return nil }
            let citation = tail[..<colon.lowerBound].drop { $0.isWhitespace }
            guard !citation.contains(where: \.isNewline), citation.count <= 80 else { return nil }
            return (citation.isEmpty ? nil : Swift::String(citation), Swift::String(tail[colon.upperBound...]))
        }

        static func sentence(_ text: Swift::String) -> Swift::String {
            var said = ""
            var word = ""
            var code = false
            var depth = 0
            var rest = text[...]
            while let character = rest.popFirst() {
                said.append(character)
                if character == "`" { code = !code }
                if !code {
                    if character == "(" { depth &+= 1 }
                    if character == ")", depth > 0 { depth -= 1 }
                    if character == ".", depth == 0, !["e.g", "i.e", "etc", "vs", "cf"].contains(word.lowercased()) {
                        let next = rest.drop { $0.isWhitespace }.first
                        if next == nil || (rest.first?.isWhitespace == true && next?.isLowercase == false) { return said }
                    }
                }
                if character.isLetter || character == "." { word.append(character) } else { word = "" }
            }
            return text
        }
    }
#endif
