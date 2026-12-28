#if Command
    package import Git
    internal import Product_Macro
    internal import Fleet

    extension Fleet.Required {
        @Memberwise
        package struct Target: Hashable, Sendable {
            package let name: Swift.String
            package let directory: Git::Git.Path
        }
    }

    extension Fleet.Required.Target {
        package func place(of file: Git::Git.Path, suffix: Swift.String = " Tests") -> Swift.String? {
            let file = file.description
            let folder = directory.description + "/"
            guard file.hasPrefix(folder), file.hasSuffix(".swift") else { return nil }
            let stem = file.dropFirst(folder.count).dropLast(6)
            return "Tests/\(name)\(suffix)/\(stem) Tests.swift"
        }
    }
#endif
