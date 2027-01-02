#if Command
    package import Git
    internal import JSON
    package import Fleet
    internal import Package
    import Product_Macro

    extension Fleet.Fork.Surface.Side {
        @Memberwise
        package struct Target: Swift.Sendable, Swift.Hashable {
            package var module: Swift.String
            package var folder: Git.Path?
            package var mode: Mode
        }
    }

    extension Fleet.Fork.Surface.Side.Target {
        init(dump target: JSON, concise: Swift.Bool) {
            let name = Swift.String(target["name"])
            let kinds = (target["settings"].array ?? []).filter { Swift.String($0["tool"]) == "swift" }.map { $0["kind"] }
            let flags = kinds.flatMap { $0["unsafeFlags"]["_0"].array ?? [] }.map { Swift.String($0) }
            let features = Swift.Set(kinds.map { Swift.String($0["enableUpcomingFeature"]["_0"]) } + flags)
            let mode = kinds.compactMap { Swift.Int(Swift.String($0["swiftLanguageMode"]["_0"]).prefix { $0 != "." }) }.last
            let path = Swift.String(target["path"])
            self.init(
                module: Package::Package.Module(of: name).name,
                folder: Fleet.Fork.Layout.path(path.isEmpty ? "Sources/\(name)" : path),
                mode: .init(
                    nonsending: features.contains("NonisolatedNonsendingByDefault"),
                    concise: features.contains("ConciseMagicFile") || mode.map { $0 >= 6 } ?? concise
                )
            )
        }

        func holds(_ path: Git.Path) -> Swift.Bool {
            folder.map(path.isWithin) ?? true
        }

        var depth: Swift.Int { folder?.components.count ?? 0 }
    }
#endif
