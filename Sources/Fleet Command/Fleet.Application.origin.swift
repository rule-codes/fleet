#if Command
    import Fleet
    import Fleet_Counted

    extension Fleet.Application {
        static func origin(of checkout: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String? {
            var directory = checkout
            var address: Swift.String?
            var passed: Swift.Set<Swift.String> = []
            while passed.insert(directory).inserted {
                let remote = try await Sweep.Lint.run(["git", "-C", directory, "remote", "get-url", "origin"])
                guard remote.code == 0 else { break }
                address = Swift.String(remote.out.filter { !$0.isWhitespace })
                guard let folder = Fleet::Fleet.Counted.Scratch.folder(ofRemote: remote.out, in: directory) else { break }
                directory = folder
            }
            return address
        }
    }
#endif
