#if Command
    package import Compiler
    package import Compiler_Symbol_Graph
    package import Fleet
    internal import Standard_Library_Extensions
    internal import SwiftParser
    internal import SwiftSyntax
    internal import Text

    extension Fleet.Fork {
        package enum Surface {}
    }

    extension Fleet.Fork.Surface {
        package static func gaps(
            upstream: [Compiler.Symbol.Graph],
            fork: [Compiler.Symbol.Graph],
            sides: (upstream: Side, fork: Side) = (Side(), Side())
        ) -> [Gap] {
            let theirs = Index(upstream)
            let ours = Index(fork)
            var gaps: [Gap] = []
            var matched: Swift.Set<Swift.String> = []
            let byComponents = Dictionary(grouping: ours.entries, by: \.symbol.components)
            for entry in theirs.entries {
                let symbol = entry.symbol
                if let found = ours.symbols[symbol.identifier] {
                    let differences = Self.differences(upstream: symbol, fork: found.symbol, indices: (theirs, ours), sides: sides)
                    guard !differences.isEmpty else { continue }
                    gaps.append(
                        Gap(
                            kind: symbol.spi ? .spi : .different,
                            module: entry.module,
                            symbol: symbol.name,
                            upstream: symbol.declaration,
                            fork: found.symbol.declaration,
                            message: differences.joined(separator: "; "),
                            group: Self.group(of: symbol, on: sides.upstream)
                        )
                    )
                    continue
                }
                let named = (byComponents[symbol.components] ?? []).filter {
                    theirs.symbols[$0.symbol.identifier] == nil && !matched.contains($0.symbol.identifier)
                }
                let near =
                    named.first(where: {
                        Self.meaning(of: $0.symbol, in: ours, on: sides.fork) == Self.meaning(of: symbol, in: theirs, on: sides.upstream)
                    }) ?? named.first
                guard let near else {
                    if ours.passes(symbol, through: entry.module) { continue }
                    let group = Self.group(of: symbol, on: sides.upstream)
                    gaps.append(
                        Gap(
                            kind: symbol.spi ? .spi : .missing,
                            module: entry.module,
                            symbol: symbol.name,
                            upstream: symbol.declaration,
                            message: "the fork declares no \(symbol.kind) \(symbol.name)\(Self.shown(spi: symbol.spi, group))",
                            group: group
                        )
                    )
                    continue
                }
                matched.insert(near.symbol.identifier)
                var differences = Self.differences(upstream: symbol, fork: near.symbol, indices: (theirs, ours), sides: sides)
                if near.module != entry.module {
                    differences.insert("the module is \(near.module), upstream \(entry.module)", at: 0)
                }
                if differences.isEmpty {
                    guard Self.placeless(near.symbol.identifier) != Self.placeless(symbol.identifier) else { continue }
                    differences = ["the compiler's identifier is \(near.symbol.identifier), upstream \(symbol.identifier)"]
                }
                gaps.append(
                    Gap(
                        kind: symbol.spi ? .spi : .different,
                        module: entry.module,
                        symbol: symbol.name,
                        upstream: symbol.declaration,
                        fork: near.symbol.declaration,
                        message: differences.joined(separator: "; "),
                        group: Self.group(of: symbol, on: sides.upstream)
                    )
                )
            }
            for relationship in theirs.relationships where ours.symbols[relationship.source] != nil {
                guard !ours.related.contains(relationship) else { continue }
                if let target = theirs.symbols[relationship.target], ours.symbols[relationship.target] == nil,
                    ours.passes(target.symbol, through: target.module)
                {
                    continue
                }
                let source = theirs.symbols[relationship.source]
                let spi = source?.symbol.spi == true
                gaps.append(
                    Gap(
                        kind: spi ? .spi : .relationship,
                        module: source?.module ?? "",
                        symbol: source?.symbol.name ?? relationship.source,
                        upstream: theirs.text(relationship),
                        message: "the fork lacks: \(theirs.text(relationship))",
                        group: source.map { Self.group(of: $0.symbol, on: sides.upstream) } ?? ""
                    )
                )
            }
            for entry in ours.entries where theirs.symbols[entry.symbol.identifier] == nil && !matched.contains(entry.symbol.identifier) {
                if theirs.passes(entry.symbol, through: entry.module) { continue }
                gaps.append(
                    Gap(
                        kind: .added,
                        module: entry.module,
                        symbol: entry.symbol.name,
                        fork: entry.symbol.declaration,
                        message: "the upstream declares no \(entry.symbol.kind) \(entry.symbol.name)",
                        group: Self.group(of: entry.symbol, on: sides.fork)
                    )
                )
            }
            for relationship in ours.relationships where theirs.symbols[relationship.source] != nil {
                guard !theirs.related.contains(relationship) else { continue }
                if let target = ours.symbols[relationship.target], theirs.symbols[relationship.target] == nil,
                    theirs.passes(target.symbol, through: target.module)
                {
                    continue
                }
                let source = ours.symbols[relationship.source]
                gaps.append(
                    Gap(
                        kind: .added,
                        module: source?.module ?? "",
                        symbol: source?.symbol.name ?? relationship.source,
                        fork: ours.text(relationship),
                        message: "the upstream lacks: \(ours.text(relationship))"
                    )
                )
            }
            return gaps
        }

        static func differences(
            upstream: Compiler.Symbol,
            fork: Compiler.Symbol,
            indices: (upstream: Index, fork: Index),
            sides: (upstream: Side, fork: Side)
        ) -> [Swift.String] {
            var differences: [Swift.String] = []
            if upstream.kind != fork.kind { differences.append("the kind is \(fork.kind), upstream \(upstream.kind)") }
            let access = (upstream: indices.upstream.access(of: upstream), fork: indices.fork.access(of: fork))
            if access.upstream != access.fork { differences.append("the access is \(access.fork), upstream \(access.upstream)") }
            if upstream.spi != fork.spi { differences.append(fork.spi ? "it is SPI, upstream not" : "it is not SPI, upstream is") }
            if Self.meaning(of: upstream, in: indices.upstream, on: sides.upstream)
                != Self.meaning(of: fork, in: indices.fork, on: sides.fork)
            {
                differences.append("the declaration differs")
            }
            let requirements = (upstream: indices.upstream.requirements(of: upstream), fork: indices.fork.requirements(of: fork))
            if Swift.Set(requirements.upstream.map(Self.existential)) != Swift.Set(requirements.fork.map(Self.existential)) {
                let shown = (upstream: requirements.upstream.joined(separator: ", "), fork: requirements.fork.joined(separator: ", "))
                differences.append("its extension requires \(Self.shown(shown.fork)), upstream \(Self.shown(shown.upstream))")
            }
            let (theirs, ours) = (Self.lasting(upstream.availability), Self.lasting(fork.availability))
            if theirs != ours {
                differences.append("its availability is \(Self.shown(ours)), upstream \(Self.shown(theirs))")
            }
            return differences
        }

        static let concurrent = "@concurrent"

        static let nonsending = "nonisolated(nonsending)"

        static func meaning(of symbol: Compiler.Symbol, in index: Index, on side: Side) -> Swift.String {
            let signature = Fleet.Fork.replacing("@frozen", in: Self.undiagnosed(symbol.signature), with: "")
            var text = index.implicit(Self.voided(Self.existential(signature)), of: symbol)
            let words = Self.undiagnosed(symbol.declaration).split { !($0.isLetter || $0.isNumber || $0 == "_" || $0 == "@") }
            if words.contains("var"), !text.contains("{") { text += "{getset}" }
            if words.contains("let"), !text.contains("{"), let range = text.firstRange(of: "staticlet") {
                text = text[..<range.lowerBound] + "staticvar" + text[range.upperBound...] + "{get}"
            }
            if side.declares(symbol) { text = Self.located(text, as: side.concise ? "#fileID" : "#filePath") }
            guard Self.isAsynchronous(symbol.declaration), words.contains("func") || words.contains("init") else { return text }
            let marks = [Self.concurrent, Self.nonsending]
            var mark = marks.first(where: { text.contains($0) }) ?? ""
            for explicit in marks { text = Fleet.Fork.replacing(explicit, in: text, with: "") }
            let isolated =
                words.contains("isolated") || words.contains(where: { $0.hasPrefix("@") && $0.hasSuffix("Actor") })
                || index.isIsolatedToItsActor(symbol)
            guard side.declares(symbol) else { return text }
            if mark.isEmpty, !isolated { mark = side.nonsending ? Self.nonsending : Self.concurrent }
            return mark + text
        }

        static func isAsynchronous(_ declaration: Swift.String) -> Swift.Bool {
            var open: [Swift.Character] = []
            var own = ""
            for character in declaration {
                if character == "(" { open.append(character) }
                if open.isEmpty { own.append(character) }
                if character == ")" { _ = open.popLast() }
            }
            if let arrow = own.firstRange(of: "->") { own = Swift.String(own[..<arrow.lowerBound]) }
            let words = own.split { !$0.isLetter }
            return words.prefix { $0 != "func" }.contains("async") || words.drop { $0 != "func" }.dropFirst(2).contains("async")
        }

        static func located(_ text: Swift.String, as place: Swift.String) -> Swift.String {
            var result = ""
            var rest = text[...]
            while let range = rest.firstRange(of: "#file") {
                result += rest[..<range.lowerBound]
                rest = rest[range.upperBound...]
                result += rest.first.map { $0.isASCII && $0.isLetter } == true ? "#file" : place
            }
            return result + rest
        }

        static func undiagnosed(_ declaration: Swift.String) -> Swift.String {
            var result = ""
            var rest = declaration[...]
            while let range = rest.firstRange(of: "@diagnose(") {
                result += rest[..<range.lowerBound]
                rest = rest[range.upperBound...]
                if let after = Self.closed(rest) { rest = after.drop(while: \.isWhitespace) } else { result += "@diagnose(" }
            }
            return result + rest
        }

        private static func closed(_ text: Swift.Substring) -> Swift.Substring? {
            var isQuoted = false
            var isEscaped = false
            var rest = text
            while let character = rest.popFirst() {
                if isEscaped {
                    isEscaped = false
                } else if character == "\"" {
                    isQuoted = !isQuoted
                } else if isQuoted {
                    isEscaped = character == "\\"
                } else if character == ")" {
                    return rest
                }
            }
            return nil
        }

        static func voided(_ text: Swift.String) -> Swift.String {
            Fleet.Fork.replacing("<s:s4Voida>", in: text, with: "()")
        }

        static func existential(_ text: Swift.String) -> Swift.String {
            var result = ""
            var rest = Swift.Substring(text)
            while let range = rest.firstRange(of: "any") {
                let before = rest[..<range.lowerBound]
                let after = rest[range.upperBound...]
                let previous = before.last ?? result.last
                let starts = previous.map { !($0.isLetter || $0.isNumber || $0 == "_") } ?? true
                let next = after.first
                let ends = next == "<" || next == "(" || next == " " && after.dropFirst().first.map { $0.isLetter || $0 == "(" } == true
                result += before
                if !(starts && ends) { result += "any" }
                rest = (starts && ends && next == " ") ? after.dropFirst() : after
            }
            return Self.unwrapped(result + rest)
        }

        static func unwrapped(_ text: Swift.String) -> Swift.String {
            var result = ""
            var rest = text[...]
            while let range = rest.firstRange(of: "(") {
                result += rest[..<range.lowerBound]
                rest = rest[range.upperBound...]
                if let (type, after) = Self.type(in: rest), after.hasPrefix(")?") || after.hasPrefix(")!") {
                    result += type
                    rest = after.dropFirst()
                } else {
                    result += "("
                }
            }
            return result + rest
        }

        private static func type(in text: Swift.Substring) -> (name: Swift.String, after: Swift.Substring)? {
            guard text.first == "<" else {
                let name = text.prefix { $0.isASCII && ($0.isLetter || $0.isNumber) || $0 == "_" || $0 == "." }
                return name.isEmpty ? nil : (Swift.String(name), text.dropFirst(name.count))
            }
            let name = text.dropFirst().prefix { $0 != "<" && $0 != ">" }
            let after = text.dropFirst().dropFirst(name.count)
            return after.first == ">" ? ("<\(name)>", after.dropFirst()) : nil
        }

        static func lasting(_ availability: Swift.String) -> Swift.String {
            availability.split(separator: "; ").compactMap { entry -> Swift.String? in
                let stated = entry.split(separator: " ")
                let words = stated.prefix { $0 != "introduced" } + stated.drop { $0 != "introduced" }.dropFirst(2)
                return words.count > 1 ? words.joined(separator: " ") : nil
            }.joined(separator: "; ")
        }

        static func placeless(_ identifier: Swift.String) -> Swift.String {
            let mark = "c:@CM@"
            guard identifier.hasPrefix(mark) else { return identifier }
            let rest = identifier.dropFirst(mark.count)
            let module = rest.prefix { $0 != "@" }
            let isObjectiveC = !module.isEmpty && rest.dropFirst(module.count).hasPrefix("@objc(")
            return isObjectiveC ? "c:@M@\(rest)" : identifier
        }

        static func shown(_ text: Swift.String) -> Swift.String {
            text.isEmpty ? "nothing" : text
        }

        static func group(of symbol: Compiler.Symbol, on side: Side) -> Swift.String {
            symbol.spi ? side.groups[symbol.identifier] ?? "" : ""
        }

        static func shown(spi: Swift.Bool, _ group: Swift.String) -> Swift.String {
            guard spi else { return "" }
            return group.isEmpty ? " (SPI)" : " (SPI \(group))"
        }
    }

    extension Fleet.Fork.Surface {
        package static func line(unmeasured checkout: Swift.String, reason: Swift.String) -> Swift.String {
            "rule codes fork surface: \(checkout): not compared: \(reason)"
        }

        package static func cause(in output: Swift.String) -> Swift.String {
            let lines = output.split(whereSeparator: \.isNewline).map { Self.plain(Swift.String($0)) }
            let errors = lines.filter { $0.contains("error: ") }
            let diagnostic = errors.first { line in
                guard let range = line.firstRange(of: ": error: ") else { return false }
                let place = line[..<range.lowerBound].split(separator: ":", omittingEmptySubsequences: false)
                return place.count >= 3 && place.suffix(2).allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
            }
            return Swift.String((diagnostic ?? errors.first ?? "").drop(while: \.isWhitespace))
        }

        package static func cause(in output: Swift.String, ended status: Swift.String) -> Swift.String {
            let found = Self.cause(in: output)
            guard found.isEmpty else { return found }
            let lines = output.split(whereSeparator: \.isNewline)
                .map { Self.plain(Swift.String($0)) }
                .filter { !$0.allSatisfy(\.isWhitespace) }
            guard !lines.isEmpty else { return "\(status), it printed nothing" }
            let last = lines.suffix(5).map { Swift.String($0.prefix(300)) }.joined(separator: " | ")
            return "\(status), no line says error; the output ends: \(last)"
        }

        static func plain(_ text: Swift.String) -> Swift.String {
            var bytes: [Swift.UInt8] = []
            var iterator = text.utf8.makeIterator()
            while let byte = iterator.next() {
                guard byte == 0x1B else {
                    bytes.append(byte)
                    continue
                }
                switch iterator.next() {
                case 0x5B:
                    while let next = iterator.next(), !(0x40...0x7E).contains(next) {}

                case 0x5D:
                    var previous: Swift.UInt8 = 0
                    while let next = iterator.next(), next != 0x07, !(previous == 0x1B && next == 0x5C) { previous = next }

                default:
                    break
                }
            }
            return Swift.String(decoding: bytes, as: Swift.UTF8.self)
        }
    }

    extension Fleet.Fork.Surface {
        package static func groups(
            of graphs: [Compiler.Symbol.Graph],
            text: (Swift.String) -> Swift.String?
        ) -> [Swift.String: Swift.String] {
            var sources: [Swift.String: Swift.String] = [:]
            var groups: [Swift.String: Swift.String] = [:]
            for graph in graphs {
                for symbol in graph.symbols where symbol.spi && symbol.line > 0 && symbol.location.hasPrefix("file://") {
                    let path = Swift.String(symbol.location.dropFirst(7))
                    let source = sources[path] ?? text(path) ?? ""
                    sources[path] = source
                    let group = Self.group(at: Swift.Int(clamping: symbol.line.underlying), in: source)
                    if !group.isEmpty { groups[symbol.identifier] = group }
                }
            }
            return groups
        }

        package static func group(at line: Swift.Int, in source: Swift.String) -> Swift.String {
            let tree = Parser.parse(source: source)
            let converter = SourceLocationConverter(fileName: "", tree: tree)
            let token = tree.tokens(viewMode: .sourceAccurate).first {
                converter.location(for: $0.positionAfterSkippingLeadingTrivia).line == line
            }
            var node = token.map(Syntax.init)
            while let current = node {
                if let attributes = current.asProtocol((any WithAttributesSyntax).self)?.attributes {
                    let named = attributes.compactMap { $0.as(AttributeSyntax.self) }.first { $0.attributeName.trimmedDescription == "_spi" }
                    if let named { return named.arguments?.trimmedDescription ?? "" }
                }
                node = current.parent
            }
            return ""
        }
    }

    extension Fleet.Fork.Surface {
        static let nominal: Swift.Set<Swift.String> = ["class", "enum", "protocol", "struct"]

        static func home(of identifier: Swift.String) -> Swift.String? {
            guard identifier.hasPrefix("s:") else { return nil }
            let digits = identifier.dropFirst(2).prefix(while: \.isNumber)
            guard let length = Swift.Int(digits), length > 0 else { return nil }
            let name = identifier.dropFirst(2).dropFirst(digits.count).prefix(length)
            return name.count == length ? Swift.String(name) : nil
        }

        static func reexported(in graph: Compiler.Symbol.Graph) -> [(identifier: Swift.String, home: Swift.String)] {
            graph.symbols.compactMap { symbol in
                guard Self.nominal.contains(symbol.kind), let home = Self.home(of: symbol.identifier), home != graph.module else { return nil }
                return (symbol.identifier, home)
            }
        }

        package static func homes(of graphs: [Compiler.Symbol.Graph]) -> Swift.Set<Swift.String> {
            Swift.Set(graphs.flatMap { Self.reexported(in: $0).map(\.home) })
        }

        package static func completed(_ graphs: [Compiler.Symbol.Graph], from homes: [Compiler.Symbol.Graph]) -> [Compiler.Symbol.Graph] {
            let symbols = Swift.Dictionary(homes.flatMap(\.symbols).map { ($0.identifier, $0) }) { first, _ in first }
            let relationships = homes.flatMap(\.relationships)
            let members = Swift.Dictionary(grouping: relationships.filter { $0.kind == "memberOf" }, by: \.target)
            let written = Swift.Dictionary(grouping: relationships, by: \.source)
            return graphs.map { graph in
                var pending = Self.reexported(in: graph).map(\.identifier)
                var visited = Swift.Set(pending)
                var seen = Swift.Set(graph.symbols.map(\.identifier))
                var added: [Compiler.Symbol] = []
                while let type = pending.popLast() {
                    for member in members[type] ?? [] where visited.insert(member.source).inserted {
                        pending.append(member.source)
                        if let symbol = symbols[member.source], seen.insert(symbol.identifier).inserted { added.append(symbol) }
                    }
                }
                guard !added.isEmpty else { return graph }
                return Compiler.Symbol.Graph(
                    module: graph.module,
                    symbols: graph.symbols + added,
                    relationships: graph.relationships + added.compactMap { written[$0.identifier] }.flatMap(\.self)
                )
            }
        }

        package static func open(of graphs: [Compiler.Symbol.Graph]) -> [Compiler.Symbol.Graph] {
            graphs.map { graph in
                let hidden = Swift.Set(graph.symbols.filter(\.spi).map(\.identifier))
                return Compiler.Symbol.Graph(
                    module: graph.module,
                    symbols: graph.symbols.filter { !$0.spi },
                    relationships: graph.relationships.filter { !hidden.contains($0.source) && !hidden.contains($0.target) }
                )
            }
        }

        package static func spi(of graphs: [Compiler.Symbol.Graph], on side: Fleet.Fork.Surface.Side) -> [Compiler.Symbol.Graph] {
            graphs.compactMap { graph in
                let symbols = graph.symbols.filter { $0.spi && !$0.isSynthesized && side.declares($0) }
                guard !symbols.isEmpty else { return nil }
                let identifiers = Swift.Set(symbols.map(\.identifier))
                let relationships = graph.relationships.filter { identifiers.contains($0.source) || identifiers.contains($0.target) }
                return Compiler.Symbol.Graph(module: graph.module, symbols: symbols, relationships: relationships)
            }
        }
    }
#endif
