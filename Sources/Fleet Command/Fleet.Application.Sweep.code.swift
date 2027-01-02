#if Command
    import Fleet

    extension Fleet.Application.Sweep {
        static func code(of name: Swift.String, in root: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            let read = try await Reports.run(["git", "ls-tree", "HEAD", "--", "Package.swift", "Sources", "Tests"], in: root)
            guard read.code == 0 else { throw .repository("git cannot read the tree of \(name): \(read.err)") }
            return read.out
        }
    }
#endif
