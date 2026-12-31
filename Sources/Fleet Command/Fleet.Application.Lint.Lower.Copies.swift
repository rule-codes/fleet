#if Command
    package import File_System
    package import Git
    package import Git_Client
    package import Fleet
    import Fleet_Compare

    extension Fleet.Application.Lint.Lower {
        package struct Copies: Sendable, Equatable {
            package var failing: [Swift.String] = []
            package var said: [Swift.String] = []
        }

        private struct Found {
            let file: Swift.String
            let text: Swift.String
        }

        static var fleet: Swift.Set<Swift.String> {
            ["coenttb", "rule-codes", "rule-forks", "rule-interfaces", "rule-law", "rule-works"]
        }

        package static func copies(at given: File.Path, git: Git.Client) -> Fleet.Application.Lint.Lower.Copies {
            do throws(Fleet::Fleet.Error) {
                return try repeated(at: given, git: git)
            } catch {
                return Copies(said: ["rule codes lint: copies of lower functions: nothing was compared: \(error)"])
            }
        }

        private static func repeated(at given: File.Path, git: Git.Client) throws(Fleet::Fleet.Error) -> Copies {
            let root = try Fleet.Application.Compose.canonical(given)
            let added = try added(at: root, git: git).filter(\.declaration.body.isWhole)
            guard !added.isEmpty else { return Copies() }
            guard let resolved = text(of: "Package.resolved", in: root) else {
                throw .unmeasured("there is no Package.resolved, so the packages this one takes are not known; resolve it")
            }
            let pins = try Fleet::Fleet.Compare.Pins(json: resolved).pins
                .filter { fleet.contains($0.key.owner) }
                .sorted { $0.key.description < $1.key.description }
            let sources = try pins.map { pin throws(Fleet::Fleet.Error) in
                (repository: pin.key, checkout: pin.value.checkout, files: try swift(in: root / File.Path(".build/checkouts/\(pin.value.checkout)")))
            }
            let needles = Swift.Set(added.map { needle(of: $0.declaration) })
            var lower: [Swift.String: [(repository: Fleet::Fleet.Repository.Slug, place: Swift.String, declaration: Fleet::Fleet.Compare.Declaration)]] = [:]
            for source in sources {
                for held in source.files where names(in: held.text, hold: needles) {
                    for declaration in Fleet::Fleet.Compare.Source(held.text).declarations where declaration.body.isWhole && declaration.isPublic {
                        lower[declaration.name, default: []].append((source.repository, "\(source.checkout)/\(held.file):\(declaration.line)", declaration))
                    }
                }
            }
            var result = Copies()
            var requirements: Fleet::Fleet.Compare.Requirements?
            for (file, declaration) in added {
                guard let found = lower[declaration.name]?.first(where: { declaration.repeats($0.declaration) }) else { continue }
                if requirements == nil { requirements = try read(at: root, and: sources.flatMap(\.files)) }
                guard requirements?.require(declaration) != true else { continue }
                result.failing.append(
                    "\(file):\(declaration.line):1: error: [lower copy] \(declaration.signature) is the same function as "
                        + "one in \(found.repository) (\(found.place)); call that one and remove this one"
                )
            }
            return result
        }

        private static func needle(of declaration: Fleet::Fleet.Compare.Declaration) -> Swift.String {
            declaration.kind == .initializer ? declaration.owner.last ?? declaration.name : declaration.name
        }

        private static func names(in text: Swift.String, hold needles: Swift.Set<Swift.String>) -> Swift.Bool {
            text.split { !($0.isLetter || $0.isNumber || $0 == "_") }.contains { needles.contains(Swift.String($0)) }
        }

        private static func read(
            at root: File.Path,
            and lower: [Found]
        ) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Compare.Requirements {
            var requirements = Fleet::Fleet.Compare.Requirements()
            for held in try swift(in: root) + lower { requirements.read(held.text) }
            return requirements
        }

        private static func swift(in package: File.Path) throws(Fleet::Fleet.Error) -> [Found] {
            let prefix = "\(package)/"
            var paths: [Swift.String] = []
            do {
                try File.Directory(package / File.Path("Sources")).walk.files { file in
                    paths.append("\(file.path)")
                    return .continue
                }
            } catch {
                throw .unmeasured("cannot read \(prefix)Sources: \(error); resolve the package")
            }
            return paths.sorted().compactMap { path in
                guard path.hasPrefix(prefix), path.hasSuffix(".swift"), !path.contains("/Generated/") else { return nil }
                let name = Swift.String(path.dropFirst(prefix.count))
                return text(of: name, in: package).map { Found(file: name, text: $0) }
            }
        }
    }
#endif
