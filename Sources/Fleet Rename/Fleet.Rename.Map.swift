#if Command
    internal import Source
    internal import Source_Swift
    internal import Source_Swift_Rename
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
            package var types: [Swift.String: Swift.String] = [:]
            package var nests: [Swift.String: Fleet.Rename.Map.Nest] = [:]
            package var members: [Swift.String: Fleet.Rename.Map.Nest] = [:]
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
                let halves = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
                guard let kind = halves.first, let rest = halves.dropFirst().first,
                    case let names = rest.split(separator: "=>", maxSplits: 1, omittingEmptySubsequences: false), names.count == 2,
                    let before = names.first, let after = names.last
                else {
                    throw .configuration("line \(index + 1) is not `<kind>: <old> => <new>`: \(line)")
                }
                let old = Swift.String(before).trimmed
                let new = Swift.String(after).trimmed
                guard !old.isEmpty, !new.isEmpty else { throw .configuration("line \(index + 1) names no old or no new name") }
                switch kind {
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

                case "type": types[Self.compact(old)] = new

                case "nest":
                    guard let nest = Fleet.Rename.Map.Nest(parsing: new) else {
                        throw .configuration("line \(index + 1): a nest line is `nest: <type> => <Call>(<label>, …)`")
                    }
                    nests[Self.compact(old)] = nest

                case "member":
                    guard let member = Fleet.Rename.Map.Nest(parsing: new) else {
                        throw .configuration("line \(index + 1): a member line is `member: <type> => <through>(<name>, …)`")
                    }
                    members[Self.compact(old)] = member

                default: refused.append("line \(index + 1): the kind is `product`, `module`, `trait`, `type`, `nest` or `member`, not `\(kind)`")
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
            var edits: [Source::Source.Swift.Rename.Edit] = []
            func rename(_ expression: ExprSyntax, by names: [Swift.String: Swift.String]) {
                guard let new = Package::Package.Manifest.Call.text(expression).flatMap({ names[$0] }) else { return }
                edits.append(.init(replacing: expression, with: "\"\(new)\""))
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
            return Self.elements(in: Source::Source.Swift.Rename.Edit.applied(edits, to: text))
        }

        static func elements(in text: Swift.String) -> Swift.String {
            let tree = Parser.parse(source: text)
            var edits: [Source::Source.Swift.Rename.Edit] = []
            for array in tree.descendants(ArrayExprSyntax.self) {
                var seen: Swift.Set<Swift.String> = []
                for element in array.elements where !seen.insert(element.expression.trimmedDescription).inserted {
                    edits.append(.init(removing: element))
                }
            }
            return Source::Source.Swift.Rename.Edit.applied(edits, to: text)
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
