#if Command
    internal import File_System
    package import Git
    package import Fleet
    internal import SwiftParser
    internal import SwiftSyntax

    extension Fleet.Source.Surface {
        package struct Page {
            let path: Git.Path
            let walker: Walker
            let tree: Syntax
            let locks: Locks
            let imports: Fleet.Source.Imports
            let converter: SourceLocationConverter

            package init(path: Git.Path, text: Swift.String) {
                let tree = Parser.parse(source: text)
                var walker = Walker()
                walker.walk(tree.statements, in: .file)
                self.path = path
                self.walker = walker
                self.tree = Syntax(tree)
                self.locks = Locks(of: Syntax(tree))
                self.imports = Fleet.Source.Imports(tree)
                self.converter = SourceLocationConverter(fileName: path.description, tree: tree)
            }
        }
    }

    extension Fleet.Source.Surface.Page {
        static let importing: Swift.Set<Swift.String> = ["foundation import", "platform framework import"]
        static let filing: Swift.Set<Swift.String> = [
            "bare file name", "extension file naming", "file name nested path", "test file suffix",
        ]
        static let witnessing: Swift.Set<Swift.String> = ["existential parameter"]
        static let naming: Swift.Set<Swift.String> = ["raw concept"]
        static let locking: Swift.Set<Swift.String> = ["legacy lock", "nonstandard lock"]
        static let yielding: Swift.Set<Swift.String> = ["task sleep"]
        static let conforming: Swift.Set<Swift.String> = ["AvoidRetroactiveConformances"]
        static let overriding: Swift.Set<Swift.String> = ["unneeded_override"]
        static let mapping: Swift.Set<Swift.String> = ["architecture foundation type"]
        static let spelling: Swift.Set<Swift.String> = [
            "NoVoidReturnOnFunctionSignature", "ReturnVoidInsteadOfEmptyTuple", "redundant_void_return", "syntactic_sugar", "void_return",
        ]

        package func passes(
            rule: Swift.String,
            line: Swift.Int,
            column: Swift.Int,
            in upstream: Fleet.Repository.Standing.Upstream
        ) -> Swift.Bool {
            if Self.filing.contains(rule) { return upstream.files.contains(converter.location(for: tree.position).file) }
            guard line > 0, column > 0 else { return false }
            let target = Fleet.Source.Surface.target(of: path, in: upstream.folders)
            if rule == "empty target" { return target.map(upstream.targets.contains) == true }
            let position = converter.position(ofLine: line, column: column)
            if Self.locking.contains(rule), let owner = locks.site(at: position) {
                return owner.map(upstream.locks.contains) == true
            }
            if rule == "nonstandard lock" { return boxes(at: position, in: upstream) || stores(at: position, in: upstream) }
            if Self.overriding.contains(rule) { return overrides(at: position, in: upstream) }
            if Self.conforming.contains(rule) { return conforms(at: position, in: upstream) }
            guard Self.importing.contains(rule) else {
                if walker.declarations.contains(where: { $0.passes(at: position, in: upstream) }) { return true }
                if Self.mapping.contains(rule) { return Fleet.Source.Surface.Unchanged.passes(at: position, in: tree, upstream: upstream.unchanged) }
                if Self.yielding.contains(rule) { return yields(at: position, in: upstream) }
                if Self.naming.contains(rule) {
                    return names(at: position, among: walker.declarations, in: upstream) || unexposed(at: position, in: upstream)
                        || local(at: position, in: upstream)
                }
                return Self.witnessing.contains(rule) && (declares(at: position, in: upstream) || witnesses(at: position, in: upstream))
            }
            let imported = walker.imports.first { Fleet.Source.Surface.Declaration.holds($0.node, position) }
            guard let imported, let target else { return false }
            return upstream.imports[target]?.contains(imported.module) == true
        }
    }

    extension Fleet.Source.Surface.Page {
        package func namesakes(line: Swift.Int, column: Swift.Int) -> Swift.Bool {
            guard line > 0, column > 0,
                let type = nearest(IdentifierTypeSyntax.self, at: converter.position(ofLine: line, column: column)),
                let module = type.moduleSelector
            else { return false }
            return module.moduleName.text != "Swift"
        }

        private func nearest<Node: SyntaxProtocol>(_ type: Node.Type, at position: AbsolutePosition) -> Node? {
            guard let token = tree.token(at: position) else { return nil }
            return Fleet.Source.Surface.Ancestors(following: Syntax(token)).first { $0.as(type) }
        }

        private func yields(at position: AbsolutePosition, in upstream: Fleet.Repository.Standing.Upstream) -> Swift.Bool {
            guard let call = nearest(FunctionCallExprSyntax.self, at: position),
                call.calledExpression.as(MemberAccessExprSyntax.self)?.declName.baseName.text == "yield",
                let function = nearest(FunctionDeclSyntax.self, at: position),
                function.name.text.lowercased().contains("yield")
            else { return false }
            let signature = Syntax(function.signature)
            return walker.declarations.contains { $0.parts.contains(signature) && upstream.declarations.contains($0.key) }
        }

        private func overrides(at position: AbsolutePosition, in upstream: Fleet.Repository.Standing.Upstream) -> Swift.Bool {
            guard let function = nearest(FunctionDeclSyntax.self, at: position)
            else { return false }
            let signature = Syntax(function.signature)
            return walker.declarations.contains { $0.parts.contains(signature) && upstream.declarations.contains($0.key) }
        }

        private func conforms(at position: AbsolutePosition, in upstream: Fleet.Repository.Standing.Upstream) -> Swift.Bool {
            guard let inherited = nearest(InheritedTypeSyntax.self, at: position),
                let conformed = Fleet.Source.Surface.Conformances.path(of: inherited.type),
                let owner = Fleet.Source.Surface.Conformances.owner(of: Syntax(inherited))
            else { return false }
            return upstream.inherits[owner]?.contains(conformed) == true
        }

        private func unexposed(at position: AbsolutePosition, in upstream: Fleet.Repository.Standing.Upstream) -> Swift.Bool {
            var widened = upstream
            widened.declarations = upstream.unexposed
            let hidden = self.hidden()
            return hidden.contains { $0.passes(at: position, in: widened) } || names(at: position, among: hidden, in: widened)
        }

        private func local(at position: AbsolutePosition, in upstream: Fleet.Repository.Standing.Upstream) -> Swift.Bool {
            var widened = upstream
            widened.declarations = upstream.local
            return Fleet.Source.Surface.locals(in: tree).contains { $0.passes(at: position, in: widened) }
        }

        private func hidden() -> [Fleet.Source.Surface.Declaration] {
            var whole = Fleet.Source.Surface.Walker(every: true)
            if let file = tree.as(SourceFileSyntax.self) { whole.walk(file.statements, in: .file) }
            let visible = Swift.Set(walker.declarations.map(\.key))
            return whole.declarations.filter { !visible.contains($0.key) }
        }

        private func boxes(at position: AbsolutePosition, in upstream: Fleet.Repository.Standing.Upstream) -> Swift.Bool {
            guard let type = nearest(ClassDeclSyntax.self, at: position),
                Fleet.Source.Surface.Declaration.holds(Syntax(type.name), position),
                let generics = type.genericParameterClause.map(Syntax.init)
            else { return false }
            return walker.declarations.contains { $0.parts.contains(generics) && upstream.declarations.contains($0.key) }
                || hidden().contains { $0.parts.contains(generics) && upstream.unexposed.contains($0.key) }
        }

        private func stores(at position: AbsolutePosition, in upstream: Fleet.Repository.Standing.Upstream) -> Swift.Bool {
            guard let variable = nearest(VariableDeclSyntax.self, at: position),
                variable.positionAfterSkippingLeadingTrivia == position,
                let owner = Fleet.Source.Surface.Conformances.owner(of: Syntax(variable))
            else { return false }
            return upstream.stored.contains(Fleet.Source.Surface.Locks.text(of: variable, in: owner))
        }

        private func names(
            at position: AbsolutePosition,
            among declarations: [Fleet.Source.Surface.Declaration],
            in upstream: Fleet.Repository.Standing.Upstream
        ) -> Swift.Bool {
            guard let binding = nearest(PatternBindingSyntax.self, at: position),
                Fleet.Source.Surface.Declaration.holds(Syntax(binding.pattern), position),
                let type = binding.typeAnnotation.map(Syntax.init)
            else { return false }
            let function = Fleet.Source.Surface.Walker.function(respelledBy: binding)
            return declarations.contains { declaration in
                guard declaration.parts.contains(type) else { return false }
                if upstream.declarations.contains(declaration.key) { return true }
                guard let function, let scope = declaration.key.split(separator: "|", omittingEmptySubsequences: false).first
                else { return false }
                let text = Fleet.Source.Surface.Walker.relative(function, to: Swift.String(scope))
                return upstream.declarations.contains("\(scope)|\(text)")
            }
        }

        private func declares(at position: AbsolutePosition, in upstream: Fleet.Repository.Standing.Upstream) -> Swift.Bool {
            guard let parameter = nearest(FunctionParameterSyntax.self, at: position),
                let key = Fleet.Source.Surface.Parameters.key(of: parameter)
            else { return false }
            return upstream.parameters.contains(key)
        }

        private func witnesses(at position: AbsolutePosition, in upstream: Fleet.Repository.Standing.Upstream) -> Swift.Bool {
            guard let member = nearest(MemberBlockItemSyntax.self, at: position),
                let shape = Fleet.Source.Surface.Walker.shapes(of: member.decl)
                    .first(where: { $0.parts.contains { Fleet.Source.Surface.Declaration.holds($0, position) } }),
                let owner = Fleet.Source.Surface.Conformances.owner(of: Syntax(member))
            else { return false }
            var conformances = Fleet.Source.Surface.Conformances(inherits: upstream.inherits)
            conformances.read(tree)
            return conformances.protocols(of: owner).contains { upstream.requirements.contains("\($0)|\(shape.text)") }
        }
    }

    extension Fleet.Source.Surface.Page {
        static func read(_ path: Git.Path, at root: Swift.String) -> Self? {
            let parsed: File_System::File.Path
            do { parsed = try File_System::File.Path(root + path.description) } catch { return nil }
            do throws(Either<File_System::File.System.Read.Full.Error, Never>) {
                let bytes: [Swift.UInt8] = try File_System::File.System.Read.Full.read(from: parsed) { span in
                    var result: [Swift.UInt8] = []
                    result.reserveCapacity(span.count)
                    for index in span.indices { result.append(Swift.UInt8(bitPattern: span[index])) }
                    return result
                }
                return .init(path: path, text: Swift.String(decoding: bytes, as: Swift.UTF8.self))
            } catch {
                return nil
            }
        }
    }
#endif
