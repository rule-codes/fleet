#if Command
    import Fleet
    import Time

    extension Fleet.Application.Sweep.Heads {
        static func moment(of held: [Swift.String], among entries: [Entry]) async throws(Fleet::Fleet.Error) -> Time.Instant? {
            var landed: [Swift.Int] = []
            var replaced: [Swift.Int] = []
            for text in held {
                let words = text.split(whereSeparator: \.isWhitespace).map(Swift.String.init)
                guard words.count == 2 else { throw .configuration("--while \"\(text)\" is not \"<repository> <commit>\"") }
                guard let entry = entries.first(where: { words[0] == "\($0.owner)/\($0.name)" || words[0] == $0.name }) else {
                    throw .configuration("--while names no public repository: \(words[0])")
                }
                let dates = try await gh([
                    "api", "repos/\(entry.owner)/\(entry.name)/compare/\(words[1])...\(entry.sha)?per_page=100",
                    "--jq", ".base_commit.commit.committer.date, .commits[].commit.committer.date",
                ])
                var times: [Swift.Int] = []
                for line in dates.split(separator: "\n") {
                    guard let time = Fleet.Application.Sweep.Claim.seconds(Swift.String(line)) else {
                        throw .configuration("\"\(line)\" is no time of a commit of \(words[0])")
                    }
                    times.append(time)
                }
                guard let own = times.first else { throw .configuration("GitHub gives no time of \(words[1]) of \(words[0])") }
                landed.append(own)
                if let next = times.filter({ $0 > own }).min() { replaced.append(next) }
            }
            guard let first = replaced.min(), let last = landed.max() else { return nil }
            return .init(secondsSinceUnixEpoch: Swift.Int64(first > last ? first.advanced(by: -1) : last))
        }
    }
#endif
