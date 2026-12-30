#if Command
    import JSON
    import File_System
    import Fleet
    import Fleet_Counted

    extension Fleet.Application.Allocations {
        static func differing(_ source: Source, scratch: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String? {
            guard source.checkout == nil else { return nil }
            let identity = source.identity.lowercased()
            let checkouts = try Self.folders(of: "\(scratch)/.build/checkouts")
            guard let pushed = checkouts.first(where: { Self.basename($0).lowercased() == identity }) else { return nil }
            for path in source.read where try Self.texts(under: path) != Self.texts(under: "\(pushed)/\(path)") {
                return try Fleet.Application.Rename.resolved(".").description
            }
            return nil
        }

        static func isEdited(_ package: Swift.String, scratch: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Bool {
            let state = "\(scratch)/.build/workspace-state.json"
            guard File(try Fleet.Application.Compose.path(state)).stat.isFile else { return false }
            return try Fleet.Application.Sweep.read(state)["object"]["dependencies"].array?.contains { dependency in
                Swift.String(dependency["state"]["name"] as JSON?) == "edited"
                    && Swift.String(dependency["packageRef"]["identity"] as JSON?) == package
            } ?? false
        }

        private static func texts(under directory: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String: Swift.String] {
            let prefix = "\(try Fleet.Application.Compose.path(directory))/"
            var texts: [Swift.String: Swift.String] = [:]
            for file in try Self.swiftFiles(under: directory) {
                let relative = file.hasPrefix(prefix) ? Swift.String(file.dropFirst(prefix.count)) : file
                guard !relative.hasPrefix(".build/") else { continue }
                texts[relative] = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
            }
            return texts
        }
    }
#endif
