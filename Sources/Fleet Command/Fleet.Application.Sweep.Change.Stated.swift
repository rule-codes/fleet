#if Command
    import Git
    import Fleet
    import Fleet_Sweep
    import Product_Macro
    import Time

    extension Fleet.Application.Sweep.Change {
        @Memberwise
        struct Stated: Swift.Equatable {
            let name: Swift.String
            let owner: Swift.String
            let before: Swift.String
            let after: Swift.String
        }
    }

    extension Fleet.Application.Sweep.Change.Stated {
        static func whole(_ changes: [Self], at times: [Swift.String: Time.Instant]) -> [Self] {
            var names: [Swift.String] = []
            var whole: [Swift.String: Self] = [:]
            func isOlder(_ commit: Swift.String, _ other: Swift.String) -> Swift.Bool {
                guard let time = times[commit], let second = times[other] else { return false }
                return time < second
            }
            for change in changes {
                guard let held = whole[change.name] else {
                    names.append(change.name)
                    whole[change.name] = change
                    continue
                }
                whole[change.name] = .init(
                    name: held.name,
                    owner: held.owner,
                    before: isOlder(change.before, held.before) ? change.before : held.before,
                    after: isOlder(change.after, held.after) ? held.after : change.after
                )
            }
            return names.compactMap { whole[$0] }
        }

        func move(at times: [Swift.String: Time.Instant]) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.Batch.Move {
            func id(_ commit: Swift.String) throws(Fleet::Fleet.Error) -> Git.Object.ID {
                guard let sha = Git.Object.ID(rawValue: commit) else { throw .configuration("\"\(commit)\" is no commit of \(name)") }
                return sha
            }
            return .init(
                repository: .init(owner: owner, name: name),
                before: try id(before),
                after: try id(after),
                at: times[after] ?? .init(secondsSinceUnixEpoch: 0)
            )
        }
    }
#endif
