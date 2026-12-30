#if Command
    package import Fleet_Manifest

    extension Manifest.Graph.Dependency {
        internal var names: [Swift::String] { [identity, name].compactMap(\.self) }

        package var owner: Swift::String? { location.flatMap(manifestForeignPackageOwner) }
    }
#endif
