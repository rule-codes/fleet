#if Command
    package import Compiler
    package import Compiler_Symbol
    package import JSON
    package import Fleet

    extension Fleet.Fork.Surface {
        package struct Side: Swift.Sendable, Swift.Hashable {
            package var mode: Mode
            package var targets: [Target]
            package var roots: [Swift.String]
            package var groups: [Swift.String: Swift.String]

            package init(
                nonsending: Swift.Bool = false,
                concise: Swift.Bool = false,
                targets: [Target] = [],
                roots: [Swift.String] = [],
                groups: [Swift.String: Swift.String] = [:]
            ) {
                self.mode = Mode(nonsending: nonsending, concise: concise)
                self.targets = targets
                self.roots = roots
                self.groups = groups
            }
        }
    }

    extension Fleet.Fork.Surface.Side {
        package init(dump: JSON, roots: [Swift.String]) {
            let concise = Self.concise(dump: dump)
            self.init(
                concise: concise,
                targets: (dump["targets"].array ?? []).map { Target(dump: $0, concise: concise) },
                roots: roots
            )
        }

        private static func concise(dump: JSON) -> Swift.Bool {
            if let modes = dump["swiftLanguageVersions"].array {
                return modes.contains { Swift.String($0).prefix { $0 != "." } == "6" }
            }
            let version = Swift.String(dump["toolsVersion"]["_version"]).prefix { $0 != "." }
            return Swift.Int(version).map { $0 >= 6 } ?? false
        }

        func mode(of symbol: Compiler.Symbol, in module: Swift.String?) -> Mode {
            let held = path(of: symbol).flatMap(Fleet.Fork.Layout.path).flatMap { path in
                targets.filter { $0.holds(path) }.max { $0.depth < $1.depth }
            }
            return (held ?? targets.first { $0.module == module })?.mode ?? mode
        }

        private func path(of symbol: Compiler.Symbol) -> Swift.Substring? {
            guard symbol.location.hasPrefix("file://") else { return nil }
            let path = symbol.location.dropFirst(7)
            let root = roots.map { $0.hasSuffix("/") ? $0 : $0 + "/" }.first { path.hasPrefix($0) }
            return root.map { path.dropFirst($0.count) }
        }

        package func declares(_ symbol: Compiler.Symbol) -> Swift.Bool {
            !symbol.location.contains("/.build/") && path(of: symbol) != nil
        }
    }
#endif
