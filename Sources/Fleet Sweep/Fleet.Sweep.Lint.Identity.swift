#if Command
    internal import Byte
    internal import NIST_FIPS_180
    internal import Fleet

    extension Fleet.Sweep.Lint {
        package enum Identity {}
    }

    extension Fleet.Sweep.Lint.Identity {
        package static let prefixes = ["Sources/Fleet Linter", "Sources/Fleet Source", "Sources/Source ", "Sources/Fleet Manifest", "Package.swift"]

        package static let packages = ["lint", "package", "package-graph", "package-manager", "source", "swift-syntax"]

        package static func id(listing: Swift.String, revisions: [Swift.String: Swift.String], rules: [Swift.String]) -> Swift.String {
            let title = title("rule lint rules 1", of: packages, at: revisions)
            let held = prefixes + rules
            return "lint:" + digest(listing: listing, title: title) { path in held.contains { path.hasPrefix($0) } }
        }

        static func title(_ name: Swift.String, of packages: [Swift.String], at revisions: [Swift.String: Swift.String]) -> Swift.String {
            Swift.Set(packages).sorted().reduce(into: name) { title, package in
                guard let revision = revisions[package] else { return }
                title += "\n\(package)\t\(revision)"
            }
        }

        static func digest(listing: Swift.String, title: Swift.String, holds: (Swift.String) -> Swift.Bool) -> Swift.String {
            let lines =
                listing.split(separator: "\n")
                .compactMap { line -> Swift.String? in
                    guard let tab = line.firstIndex(of: "\t") else { return nil }
                    let path = Swift.String(line[line.index(after: tab)...])
                    guard holds(path) else { return nil }
                    let object = line[..<tab].split(separator: " ").last.map(Swift.String.init) ?? ""
                    return "\(path)\t\(object)"
                }
                .sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
            var text = title
            for line in lines { text += "\n" + line }
            let bytes = text.utf8.map(Byte.init(_:))
            return NIST.FIPS.`180`.SHA256.digest(bytes).hex
        }
    }
#endif
