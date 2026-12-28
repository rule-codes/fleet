#if Command
    package import Git
    package import Package_Manager_Model
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Fork.Layout {
        @Memberwise
        package struct Target: Swift.Hashable {
            package var folder: Git.Path?
            package var manifest: Package.Manifest.Target
        }
    }

    extension Fleet.Fork.Layout.Target {
        var isRead: Swift.Bool {
            switch manifest.kind {
            case .regular, .executable, .macro, .system: true
            case .test, .plugin, .binary: false
            }
        }

        var depth: Swift.Int { folder?.components.count ?? 0 }
    }
#endif
