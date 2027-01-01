#if Command
    import Fleet
    import Time

    extension Fleet.Application.Sweep.Change {
        static func times(of changes: [Stated], in folder: Swift.String, site: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String: Time.Instant] {
            var commits: [Swift.String: Swift.Set<Swift.String>] = [:]
            for change in changes { commits["\(change.owner)/\(change.name)", default: []].formUnion([change.before, change.after]) }
            var times: [Swift.String: Time.Instant] = [:]
            for (repository, commits) in commits.sorted(by: { $0.key < $1.key }) {
                let root = "\(folder)/\(repository)"
                let named = commits.sorted()
                _ = try await git(["init", "--quiet", "--bare", root])
                _ = try await git(["-C", root, "fetch", "--quiet", "--depth=1", "--filter=tree:0", "\(site)/\(repository)"] + named)
                for line in try await git(["-C", root, "log", "--no-walk", "--format=%H %ct"] + named).split(separator: "\n") {
                    let words = line.split(separator: " ").map(Swift.String.init)
                    guard words.count == 2, let seconds = Swift.Int64(words[1]) else { throw .process("git gives no time of a commit of \(repository): \(line)") }
                    times[words[0]] = .init(secondsSinceUnixEpoch: seconds)
                }
            }
            return times
        }

        private static func git(_ arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String {
            let run = try await Fleet.Application.Sweep.Lint.run(["git"] + arguments)
            guard run.code == 0 else { throw .process("git \(arguments.joined(separator: " ")) failed: \(run.err)") }
            return run.out
        }
    }
#endif
