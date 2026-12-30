#if Manifest
    public import SwiftSyntax

    extension Manifest {
        public struct Graph: Sendable {
            public var name: Swift::String?
            public var position: AbsolutePosition?
            public var products: [Product] = []
            public var executables: [Product] = []
            public var targets: [Target] = []
            public var traits: [Swift::String] = []
            public var defaults: [Swift::String] = []
            public var enabled: [Swift::String: [Swift::String]] = [:]
            public var dependencies: [Dependency] = []
            public var pluginPackages: Swift::Set<Swift::String> = []
            public var unhandledSourceShape: Swift::String?

            public init() {}
        }
    }

    extension Manifest.Graph {
        public init(tree: SourceFileSyntax) {
            let visitor = ManifestGraphVisitor(accessorsOf: tree)
            visitor.read(tree)
            self = visitor.graph
            self.unhandledSourceShape = visitor.unhandledSourceShape
            let names = Swift::Set(targets.map(\.name))
            targets = targets.map { target in
                var target = target
                target.edges = target.edges.map { edge in
                    guard case .target(let name) = edge.reference, !names.contains(name) else { return edge }
                    var edge = edge
                    edge.reference = .product(name, package: name)
                    return edge
                }
                return target
            }
        }

        public var defaultTraits: Swift::Set<Swift::String> {
            var on: Swift::Set<Swift::String> = []
            var stack = defaults
            while let name = stack.popLast() {
                guard on.insert(name).inserted else { continue }
                stack += enabled[name] ?? []
            }
            return on
        }

        public func target(named name: Swift::String) -> Target? {
            targets.first { $0.name == name }
        }

        public func closure(of target: Swift::String) -> Swift::Set<Swift::String> {
            var seen: Swift::Set<Swift::String> = []
            var stack = [target]
            while let name = stack.popLast() {
                guard seen.insert(name).inserted, let target = self.target(named: name) else { continue }
                for edge in target.edges where !edge.gated {
                    if case .target(let next) = edge.reference { stack.append(next) }
                }
            }
            return seen
        }

        public func packages(reachedBy targets: Swift::Set<Swift::String>) -> Swift::Set<Swift::String> {
            var packages: Swift::Set<Swift::String> = []
            for name in targets {
                for edge in self.target(named: name)?.edges ?? [] where !edge.gated {
                    if case .product(_, let package) = edge.reference { packages.insert(package) }
                }
            }
            return packages
        }

        public func macros(implementedBy name: Swift::String) -> [Swift::String] {
            targets.filter { $0.kind == .macro && $0.edges.contains { $0.reference == .target(name) } }.map(\.name)
        }

        func macroGroup(of name: Swift::String) -> Swift::Set<Swift::String> {
            var group: Swift::Set<Swift::String> = [name]
            for macro in targets where macro.kind == .macro {
                var members: Swift::Set<Swift::String> = [macro.name]
                for edge in macro.edges {
                    if case .target(let target) = edge.reference { members.insert(target) }
                }
                for target in targets where target.kind != .test && target.edges.contains(where: { $0.reference == .target(macro.name) }) {
                    members.insert(target.name)
                }
                if members.contains(name) { group.formUnion(members) }
            }
            return group
        }
    }

    extension Manifest.Graph: Swift.Equatable {}
    extension Manifest.Graph: Swift.Hashable {}
#endif
