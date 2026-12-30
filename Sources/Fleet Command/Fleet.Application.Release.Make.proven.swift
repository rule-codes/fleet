#if Command
    import File_System
    import Fleet

    extension Fleet.Application.Release.Make {
        static func proven(_ steps: [Fleet.Application.Release.Step], in root: Swift.String, beside remote: Swift.String) async throws(Fleet::Fleet.Error) {
            let copies = "\(root)/before"
            Fleet.Application.Sweep.remove(copies)
            let place = "\(copies)/\(Fleet.organization)"
            try Fleet.Application.Compose.make(place)
            for name in try Fleet.Application.Sweep.Graph.entries(of: "\(remote)/\(Fleet.organization)") where !name.hasPrefix(".") {
                _ = try await Fleet.Application.Release.Derived.git(["clone", "--quiet", "--bare", "\(remote)/\(Fleet.organization)/\(name)", "\(place)/\(name)"])
                _ = try await Fleet.Application.Release.Derived.git(["-C", "\(place)/\(name)", "config", "receive.shallowUpdate", "true"])
            }
            for step in steps {
                if !File(try Fleet.Application.Compose.path("\(place)/\(step.name)/HEAD")).stat.exists {
                    try await Fleet.Application.Release.Copy.create(step, from: "\(root)/fleet/\(step.name)", in: copies)
                }
                _ = try await Fleet.Application.Release.Derived.git(
                    ["-C", "\(root)/fleet/\(step.name)", "push", "--quiet", "\(place)/\(step.name)", "\(step.release):refs/tags/\(step.version)"]
                )
            }
            let project = Fleet.Application.Release.Try(copies: copies, into: "\(root)/before-build", timeout: 65535)
            if let failure = try await project.whole(steps) {
                throw .repository("the set does not build by version, so no tag was made: \(failure)")
            }
        }
    }
#endif
