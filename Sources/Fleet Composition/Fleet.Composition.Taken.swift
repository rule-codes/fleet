#if Command
    package import Package_Manager_Model
    internal import Package_Manager_Syntax
    package import Fleet
    internal import SwiftParser
    internal import SwiftSyntax
    package import Version

    extension Fleet.Composition {
        package struct Taken: Swift.Sendable, Swift.Hashable {
            package let address: Swift.String
            package let says: Swift.String
            package let requirement: Package.Requirement?

            package init(address: Swift.String, says: Swift.String, requirement: Package.Requirement? = nil) {
                self.address = address
                self.says = says
                self.requirement = requirement
            }
        }
    }

    extension Fleet.Composition.Taken {
        package init(_ dependency: Package.Dependency.Evaluation) {
            switch dependency.source {
            case .fileSystem(_, let path):
                self.init(address: path, says: "path: \"\(path)\"")

            case .sourceControl(_, .local(let path), _):
                self.init(address: path, says: "path: \"\(path)\"")

            case .sourceControl(_, .remote(let address), let requirement):
                self.init(address: "\(address)", says: Self.says(requirement), requirement: requirement)

            case .registry(let identity, let requirement):
                self.init(address: "\(identity.scope).\(identity.name)", says: Self.says(requirement), requirement: requirement)
            }
        }

        package static func taken(in manifest: Swift.String) -> [Fleet.Composition.Taken] {
            Package.Manifest.Call.all(in: Parser.parse(source: manifest)).filter { $0.factory == "package" }.map(Self.init)
        }

        private init(_ call: Package.Manifest.Call) {
            if let path = call.argument("path") {
                self.init(address: call.text("path") ?? path.trimmedDescription, says: "path: \(path.trimmedDescription)")
                return
            }
            guard let place = call.argument("url") ?? call.argument("id") else {
                self.init(address: call.syntax.trimmedDescription, says: "no url, id or path")
                return
            }
            let address = Package.Manifest.Call.text(place) ?? place.trimmedDescription
            guard let stated = call.requirement else {
                self.init(address: address, says: "no version")
                return
            }
            let written = stated.argument.expression.trimmedDescription
            self.init(
                address: address,
                says: stated.value.map(Self.says) ?? stated.argument.label.map { "\($0.text): \(written)" } ?? written,
                requirement: stated.value
            )
        }

        package static func says(_ requirement: Package.Requirement) -> Swift.String {
            switch requirement {
            case .from(let version): "from: \"\(version)\""
            case .upToNextMajor(let version): "from: \"\(version)\""
            case .upToNextMinor(let version): ".upToNextMinor(from: \"\(version)\")"
            case .range(let range): Self.says(range)
            case .exact(let version): "exact: \"\(version)\""
            case .branch(let branch): "branch: \"\(branch)\""
            case .revision(let commit): "revision: \"\(commit)\""
            }
        }

        private static func says(_ range: Version.Range<Version.Semantic>) -> Swift.String {
            let lower: Swift.String =
                switch range.lower {
                case .unbounded: ""
                case .inclusive(let version), .exclusive(let version): "\"\(version)\""
                }
            return switch range.upper {
            case .unbounded: "\(lower)..."
            case .inclusive(let version): "\(lower)...\"\(version)\""
            case .exclusive(let version): "\(lower)..<\"\(version)\""
            }
        }

        package var isVersioned: Swift.Bool {
            switch requirement {
            case .from, .upToNextMajor, .upToNextMinor, .range, .exact: true
            case .branch, .revision, nil: false
            }
        }

        package func isMet(by versions: some Swift.Sequence<Version.Semantic>) -> Swift.Bool {
            switch requirement {
            case .from(let version), .upToNextMajor(let version), .upToNextMinor(let version), .exact(let version): versions.contains(version)
            case .range(let range): versions.contains(where: range.contains)
            case .branch, .revision, nil: false
            }
        }
    }
#endif
