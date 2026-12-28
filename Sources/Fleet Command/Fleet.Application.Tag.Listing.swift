#if Command
    import Git
    import Fleet
    import Fleet_Sweep
    import Version

    extension Fleet.Application.Tag {
        struct Listing: Swift.Sendable, Swift.Equatable {
            var main: Swift.String
            var tags: [Fleet::Fleet.Sweep.Tag]
            var newest: Fleet::Fleet.Sweep.Tag?
        }
    }

    extension Fleet.Application.Tag.Listing {
        init?(_ text: Swift.String) {
            let main = text.split(separator: "\n").lazy.map { $0.split(separator: "\t") }.first { $0.count == 2 && $0[1] == "refs/heads/main" }
            guard let main else { return nil }
            self.init(
                main: Swift.String(main[0]),
                tags: Fleet::Fleet.Sweep.Tag.tags(in: text),
                newest: Fleet::Fleet.Sweep.Tag.latest(in: text)
            )
        }

        func tag(_ version: Version.Semantic) -> Fleet::Fleet.Sweep.Tag? {
            tags.first { $0.version == version }
        }
    }
#endif
