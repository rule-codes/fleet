#if Command && !os(Windows)
    import Byte
    import Package_Manager_Model
    internal import Fleet
    import Fleet_Shell

    extension Fleet.Guard {
        package enum Resolution {}
    }

    extension Fleet.Guard.Resolution {
        static let advice =
            "Resolve with a full `swift package update` or `swift package resolve` (Xcode: Update to Latest Package Versions); "
            + "to drop local changes to the file, `git restore Package.resolved`. "
            + "If an update breaks on a package, fix that package upstream, or file it, and update again."
        static let written = "Package.resolved is written by SwiftPM, never by hand. " + advice
        static let pinned = "a revision: or exact: requirement pins a dependency. Depend on a branch or a version range. " + advice

        // swift-linter:disable:next raw concept
        // REASON: the path written may be no valid path, and its last component names the file all the same
        package static func reason(path: Swift.String, old: Swift.String, new: Swift.String) -> Swift.String? {
            if isOutput(path) { return nil }
            let name = Fleet.Shell.name(of: path)
            if name == "Package.resolved" { return written }
            return Package.Manifest.isFileName(name) && pins(from: old, to: new) ? pinned : nil
        }

        // swift-linter:disable:next raw concept
        // REASON: the path written may be no valid path, and its components are read all the same
        static func isOutput(_ path: Swift.String) -> Swift.Bool { path.split(separator: "/").contains(".build") }

        private static func pins(from old: Swift.String, to new: Swift.String) -> Swift.Bool {
            do throws(Package.Dependency.Declaration.Parser.Error) {
                return try Package.Manifest.pins(from: old.utf8.map(Byte.init(bitPattern:)), to: new.utf8.map(Byte.init(bitPattern:)))
            } catch {
                return Substitution.pins(in: new) > Substitution.pins(in: old)
            }
        }
    }
#endif
