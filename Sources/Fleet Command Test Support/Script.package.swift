#if Command && !os(Windows)
    package import File_System
    import Fleet

    import Fleet_Command

    extension Script {
        package static func package(_ name: Swift.String, taking dependency: Swift.String, in directory: File.Path) async throws -> Swift.String {
            let root: File.Path = "\(directory)/\(name)"
            let module = "\(name)_module"
            let taken = dependency.isEmpty ? "" : ".package(url: \"https://github.com/\(Fleet.organization)/\(dependency)\", branch: \"main\")"
            let product = dependency.isEmpty ? "" : ".product(name: \"\(dependency)_module\", package: \"\(dependency)\")"
            try Fleet.Application.Compose.make("\(root)/Sources/\(module)")
            try Fleet.Application.Compose.write(
                """
                // swift-tools-version: 6.4
                import PackageDescription

                let package = Package(
                    name: "\(name)",
                    products: [.library(name: "\(module)", targets: ["\(module)"])],
                    dependencies: [\(taken)],
                    targets: [.target(name: "\(module)", dependencies: [\(product)])]
                )

                """,
                at: "\(root)/Package.swift"
            )
            try Fleet.Application.Compose.write("public let \(name) = 1\n", at: "\(root)/Sources/\(module)/\(module).swift")
            _ = try await Self.run(["git", "init", "--quiet", "--initial-branch", "main"], in: root)
            return try await Self.commit(in: root)
        }
    }
#endif
