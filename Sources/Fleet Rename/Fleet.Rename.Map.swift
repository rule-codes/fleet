#if Command
    package import Fleet
    import Standard_Library_Extensions
    import SwiftParser
    import SwiftSyntax
    internal import Package
    internal import Package_Manager_Syntax

    extension Fleet.Rename {
        package struct Map: Sendable, Hashable {
            package var products: [Swift.String: Swift.String]
            package var modules: [Swift.String: Swift.String]
            package var traits: [Swift.String: [Swift.String: Swift.String]]
            package private(set) var refused: [Swift.String] = []

            package init(
                products: [Swift.String: Swift.String] = [:],
                modules: [Swift.String: Swift.String] = [:],
                traits: [Swift.String: [Swift.String: Swift.String]] = [:]
            ) {
                self.products = products
                self.modules = modules
                self.traits = traits
            }
        }
    }

    extension Fleet.Rename.Map {
        package init(parsing text: Swift.String) throws(Fleet.Error) {
            self.init()
            for (index, raw) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let line = raw.drop(while: \.isWhitespace)
                if line.isEmpty || line.hasPrefix("#") { continue }
                guard let kind = Fleet.Rename.Halves(line, around: ":"), let names = Fleet.Rename.Halves(kind.after, around: "=>") else {
                    throw .configuration("line \(index + 1) is not `<kind>: <old> => <new>`: \(line)")
                }
                let old = Swift.String(names.before).trimmed
                let new = Swift.String(names.after).trimmed
                guard !old.isEmpty, !new.isEmpty else { throw .configuration("line \(index + 1) names no old or no new name") }
                switch kind.before {
                case "product": products[old] = new

                case "module":
                    guard !new.contains(".") else {
                        refused.append("line \(index + 1): `\(new)` is no module name: \(line)")
                        continue
                    }
                    modules[old] = new

                case "trait":
                    let words = old.split(separator: " ", maxSplits: 1).map(Swift.String.init)
                    guard words.count == 2 else {
                        throw .configuration("line \(index + 1): a trait line is `trait: <package> <old> => <new>`")
                    }
                    traits[words[0], default: [:]][words[1].trimmed] = new

                default: refused.append("line \(index + 1): the kind is `product`, `module` or `trait`, not `\(kind.before)`")
                }
            }
        }

        package func owned(by manifest: Swift.String) -> Swift.Set<Swift.String> {
            let kinds: Swift.Set = ["target", "executableTarget", "testTarget", "macro", "systemLibrary", "binaryTarget", "plugin"]
            var owned: Swift.Set<Swift.String> = []
            for call in Package::Package.Manifest.Call.all(in: Parser.parse(source: manifest)) {
                guard let factory = call.factory, kinds.contains(factory), let name = call.text("name") else { continue }
                let module = Package::Package.Module(of: name).name
                if modules[module] != nil { owned.insert(module) }
            }
            return owned
        }

        package func manifest(_ text: Swift.String) -> Swift.String {
            guard !products.isEmpty || !traits.isEmpty else { return text }
            let tree = Parser.parse(source: text)
            var edits: [Fleet.Rename.Edit] = []
            func rename(_ expression: ExprSyntax, by names: [Swift.String: Swift.String]) {
                guard let new = Package::Package.Manifest.Call.text(expression).flatMap({ names[$0] }) else { return }
                edits.append(
                    .init(
                        start: expression.positionAfterSkippingLeadingTrivia.utf8Offset,
                        end: expression.endPositionBeforeTrailingTrivia.utf8Offset,
                        text: "\"\(new)\""
                    )
                )
            }
            for call in Package::Package.Manifest.Call.all(in: tree) {
                if call.factory == "package", let renamed = call.address.flatMap({ traits[$0.identity] }) {
                    for element in call.elements("traits") ?? [] {
                        let trait = Package::Package.Manifest.Call(element)
                        rename(trait?.factory == "trait" ? trait?.argument("name") ?? element : element, by: renamed)
                    }
                } else if call.factory == "product", let name = call.argument("name") {
                    rename(name, by: products)
                }
            }
            guard !edits.isEmpty else { return text }
            return Self.elements(in: Fleet.Rename.Edit.applied(edits, to: text))
        }

        package func source(_ text: Swift.String) -> Swift.String {
            guard !modules.isEmpty else { return text }
            let tree = Parser.parse(source: text)
            var edits: [Fleet.Rename.Edit] = []
            var taken: Swift.Set<Swift.String> = []
            for token in tree.tokens(viewMode: .sourceAccurate) {
                guard let new = modules[token.text] else { continue }
                let next = token.nextToken(viewMode: .sourceAccurate)
                let imported =
                    token.parent?.is(ImportPathComponentSyntax.self) == true
                    && token.parent?.previousToken(viewMode: .sourceAccurate)?.tokenKind != .period
                let selected = next?.tokenKind == .colonColon
                let qualified =
                    next?.tokenKind == .period && token.text.contains("_")
                    && token.previousToken(viewMode: .sourceAccurate)?.tokenKind != .period
                guard imported || selected || qualified else { continue }
                if imported { taken.insert(new) }
                edits.append(
                    .init(
                        start: token.positionAfterSkippingLeadingTrivia.utf8Offset,
                        end: token.endPositionBeforeTrailingTrivia.utf8Offset,
                        text: new
                    )
                )
            }
            guard !edits.isEmpty else { return text }
            return Self.imports(in: Fleet.Rename.Edit.applied(edits, to: text), of: taken)
        }

        static func imports(in text: Swift.String, of modules: Swift.Set<Swift.String>) -> Swift.String {
            let tree = Parser.parse(source: text)
            var kept: [Swift.String: CodeBlockItemSyntax] = [:]
            var edits: [Fleet.Rename.Edit] = []
            let bytes = [Swift.UInt8](text.utf8)
            for item in tree.statements {
                guard let declaration = item.item.as(ImportDeclSyntax.self), declaration.importKindSpecifier == nil else { continue }
                let module = declaration.path.trimmedDescription
                guard modules.contains(module) else { continue }
                guard let earlier = kept[module] else {
                    kept[module] = item
                    continue
                }
                let stated = !declaration.modifiers.isEmpty
                let earlierStated = earlier.item.as(ImportDeclSyntax.self)?.modifiers.isEmpty == false
                let removed = stated && !earlierStated ? earlier : item
                if removed.id == earlier.id { kept[module] = item }
                let first = removed.position.utf8Offset == 0
                let start = first ? removed.positionAfterSkippingLeadingTrivia : removed.position
                var end = removed.endPosition.utf8Offset
                if first, bytes.indices.contains(end), bytes[end] == Swift.UInt8(ascii: "\n") { end &+= 1 }
                edits.append(.init(start: start.utf8Offset, end: end, text: ""))
            }
            return Fleet.Rename.Edit.applied(edits, to: text)
        }

        static func elements(in text: Swift.String) -> Swift.String {
            let tree = Parser.parse(source: text)
            var edits: [Fleet.Rename.Edit] = []
            for array in tree.descendants(ArrayExprSyntax.self) {
                var seen: Swift.Set<Swift.String> = []
                for element in array.elements where !seen.insert(element.expression.trimmedDescription).inserted {
                    edits.append(.init(start: element.position.utf8Offset, end: element.endPosition.utf8Offset, text: ""))
                }
            }
            return Fleet.Rename.Edit.applied(edits, to: text)
        }
    }

    extension SyntaxProtocol {
        fileprivate func descendants<Node: SyntaxProtocol>(_ kind: Node.Type) -> [Node] {
            var found: [Node] = []
            for child in children(viewMode: .sourceAccurate) {
                if let node = child.as(Node.self) { found.append(node) }
                found.append(contentsOf: child.descendants(kind))
            }
            return found
        }
    }

    extension Swift.String {
        fileprivate var trimmed: Swift.String {
            Swift.String(drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        }
    }
#endif
