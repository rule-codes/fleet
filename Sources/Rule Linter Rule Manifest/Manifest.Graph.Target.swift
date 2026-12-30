#if Command
    internal import File_System
    internal import Fleet_Manifest
    internal import Path

    extension Manifest.Graph.Target {
        internal func swiftFiles(in checkout: Swift::String) -> [(path: Swift::String, text: Swift::String)] {
            guard let folder = directory?.path.portable else { return [] }
            return manifestSwiftFiles(under: checkout + "/" + folder)
        }
    }
#endif
