#if Command
    import Product_Macro
    package import Fleet
    import SwiftParser
    import SwiftSyntax
    internal import Package

    extension Fleet.Readme {
        @Memberwise
        package struct Manifest: Sendable, Hashable {
            @Default([])
            package let products: [Product]
            @Default([])
            package let traits: [Swift.String]
            @Default([])
            package let enabled: [Swift.String]
            @Default([])
            package let platforms: [Swift.String]
            @Default([])
            package let supports: [Swift.String]
            @Default([])
            package let sources: [Swift.String]
            /// The name of each regular and executable target, by its folder.
            @Default([:])
            package let targets: [Swift.String: Swift.String]
        }
    }

    extension Fleet.Readme.Manifest {
        package init(_ text: Swift.String) {
            let visitor = Visitor()
            visitor.walk(Parser.parse(source: text))
            guard let package = visitor.package else {
                self.init()
                return
            }
            func elements(_ label: Swift.String) -> [ExprSyntax] {
                let argument = package.arguments.first { $0.label?.text == label }
                return argument?.expression.as(ArrayExprSyntax.self)?.elements.map(\.expression) ?? []
            }
            var products: [Fleet.Readme.Product] = []
            for element in elements("products") {
                guard let call = element.as(FunctionCallExprSyntax.self), let kind = Self.member(call),
                    let name = Self.argument(call, "name").flatMap(Self.literal)
                else { continue }
                products.append(.init(name: name, kind: kind))
            }
            var traits: [Swift.String] = []
            var enabled: [Swift.String] = []
            for element in elements("traits") {
                if let name = Self.literal(element) {
                    traits.append(name)
                } else if let call = element.as(FunctionCallExprSyntax.self), Self.member(call) == "default",
                    let names = Self.argument(call, "enabledTraits")?.as(ArrayExprSyntax.self)
                {
                    enabled += names.elements.compactMap { Self.literal($0.expression) }
                } else if let call = element.as(FunctionCallExprSyntax.self), Self.member(call) == "trait",
                    let name = Self.argument(call, "name").flatMap(Self.literal)
                {
                    traits.append(name)
                }
            }
            var platforms: [Swift.String] = []
            for element in elements("platforms") {
                guard let call = element.as(FunctionCallExprSyntax.self), let platform = Self.member(call),
                    let version = call.arguments.first?.expression
                else { continue }
                let spelled: Swift.String =
                    if let literal = Self.literal(version) {
                        literal
                    } else if let member = version.as(MemberAccessExprSyntax.self)?.declName.baseName.text, member.hasPrefix("v") {
                        Swift.String(member.dropFirst().map { $0 == "_" ? "." : $0 })
                    } else {
                        version.trimmedDescription
                    }
                platforms.append("\(platform) \(spelled)")
            }
            var supports: [Swift.String] = []
            var sources: [Swift.String] = []
            var targets: [Swift.String: Swift.String] = [:]
            for element in elements("targets") {
                guard let call = element.as(FunctionCallExprSyntax.self), let kind = Self.member(call),
                    kind == "target" || kind == "executableTarget",
                    let name = Self.argument(call, "name").flatMap(Self.literal)
                else { continue }
                let path = Self.argument(call, "path").flatMap(Self.literal) ?? "Sources/\(name)"
                sources.append(path)
                targets[path] = name
                if kind == "target", name.hasSuffix("Test Support") { supports.append(path) }
            }
            self.init(products: products, traits: traits, enabled: enabled, platforms: platforms, supports: supports, sources: sources, targets: targets)
        }

        package func trait(of library: Swift.String) -> Swift.String? {
            var words = library.split(separator: " ").dropFirst()
            var suffixes: Swift.Set<Swift.String> = []
            while !words.isEmpty {
                suffixes.insert(words.joined())
                words = words.dropFirst()
            }
            return traits.filter { !enabled.contains($0) && suffixes.contains(Swift.String($0.filter { $0 != "_" })) }
                .max { $0.count < $1.count }
        }

        package var libraries: [Swift.String] { products.filter { $0.kind == "library" }.map(\.name) }

        /// The module of the target in `folder`, where the README counts its declarations and does not list them: no
        /// library product has its name, and most of its Swift `files` stand in a folder named Generated.
        package func counted(_ folder: Swift.String, files: [Swift.String]) -> Swift.String? {
            guard let name = targets[folder], !libraries.contains(name) else { return nil }
            guard files.count(where: { $0.contains("/Generated/") }) * 2 > files.count else { return nil }
            return Package::Package.Module(of: name).name
        }

        package var module: Swift.String? {
            libraries.first.map { Package::Package.Module(of: $0).name }
        }

        static func member(_ call: FunctionCallExprSyntax) -> Swift.String? {
            call.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text
        }

        static func argument(_ call: FunctionCallExprSyntax, _ label: Swift.String) -> ExprSyntax? {
            call.arguments.first { $0.label?.text == label }?.expression
        }

        static func literal(_ expression: ExprSyntax) -> Swift.String? {
            guard let literal = expression.as(StringLiteralExprSyntax.self) else { return nil }
            var text = ""
            for segment in literal.segments {
                guard let piece = segment.as(StringSegmentSyntax.self) else { return nil }
                text += piece.content.text
            }
            return text
        }
    }
#endif
