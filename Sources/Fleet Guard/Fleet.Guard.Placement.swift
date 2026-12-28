#if Command && !os(Windows)
    import Git
    import Git_Client
    import Path
    internal import Fleet
    import Fleet_Shell

    extension Fleet.Guard {
        package enum Placement {}
    }

    extension Fleet.Guard.Placement {
        package static func reason(
            // swift-linter:disable:next raw concept
            // REASON: the path a tool call names may be no valid path, and a folder above it may still be a repository
            _ path: Swift.String,
            root: (Swift.String) -> Swift.String? = Self.root,
            ignored: (Swift.String, Swift.String) -> Swift.Bool = Self.ignored
        ) -> Swift.String? {
            if path.split(separator: "/").contains(where: { $0 == ".build" || $0 == "DerivedData" }) { return nil }
            guard let root = root(path) else { return nil }
            let relative = path.dropFirst(root.count).split(separator: "/").joined(separator: "/")
            guard !relative.isEmpty, ignored(root, relative) else { return nil }
            return "\(relative) is a path \(Fleet.Shell.name(of: root))'s .gitignore does not admit. "
                + "A repository holds only what its .gitignore admits: write notes, reports and scratch files to your session's scratchpad, "
                + "record state in a GitHub issue, and propose a change to the shared .gitignore only with its reason."
        }

        // swift-linter:disable:next raw concept
        // REASON: the path a command places may be no valid path, and a folder above it may still be a repository
        package static func root(_ path: Swift.String) -> Swift.String? { Fleet.Shell.ancestor(of: path, holding: ".git") }

        package static func ignored(_ root: Swift.String, _ relative: Swift.String) -> Swift.Bool {
            guard let folder = Path(checking: root), let path = Path(checking: relative) else { return false }
            do throws(Git.Client.Error) {
                return try Git.Client().ignored(path, at: folder, timeout: .seconds(3))
            } catch {
                return false
            }
        }
    }
#endif
