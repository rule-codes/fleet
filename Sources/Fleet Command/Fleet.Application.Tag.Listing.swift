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
            let main = text.split(separator: "\n").lazy.compactMap { line -> Swift.Substring? in
                let fields = line.split(separator: "\t")
                return fields.count == 2 && fields[1] == "refs/heads/main" ? fields[0] : nil
            }.first
            guard let main else { return nil }
            self.init(
                main: Swift.String(main),
                tags: Fleet::Fleet.Sweep.Tag.tags(in: text),
                newest: Fleet::Fleet.Sweep.Tag.latest(in: text)
            )
        }

        func tag(_ version: Version.Semantic) -> Fleet::Fleet.Sweep.Tag? {
            tags.first { $0.version == version }
        }
    }
#endif
