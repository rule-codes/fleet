#if Command
    package import Fleet
    package import Git
    package import JSON
    import Product_Macro
    package import Time

    extension Fleet.Sweep.Batch {
        @Memberwise
        package struct Move: Swift.Sendable, Swift.Hashable {
            package let repository: Fleet.Repository.Slug
            package let before: Git.Object.ID
            package let after: Git.Object.ID
            package let at: Time.Instant
        }
    }

    extension Fleet.Sweep.Batch.Move {
        package init(json: JSON) throws(Fleet.Error) {
            guard let repository = Fleet.Repository.Slug(Swift.String(json["repository"])),
                let before = Git.Object.ID(rawValue: Swift.String(json["before"])),
                let after = Git.Object.ID(rawValue: Swift.String(json["after"])),
                let seconds = Swift.Int(json["at"])
            else { throw .configuration("a group holds a change with no repository, commit or time: \(json.serialize())") }
            self.init(repository: repository, before: before, after: after, at: .init(secondsSinceUnixEpoch: Swift.Int64(seconds)))
        }

        package var json: JSON {
            .object([
                ("repository", .string("\(repository)")), ("before", .string(before.description)), ("after", .string(after.description)),
                ("at", .number(Swift.Int(at.seconds))),
            ])
        }

        package var said: Swift.String { "\(repository) \(after.description.prefix(12))" }
    }
#endif
