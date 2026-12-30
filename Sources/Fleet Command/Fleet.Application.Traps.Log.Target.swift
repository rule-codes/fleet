#if Command
    import Fleet

    extension Fleet.Application.Traps.Log {
        struct Target: Hashable {
            let spelled: Swift.String
        }
    }

    extension Fleet.Application.Traps.Log.Target {
        init?(quoted line: Swift.Substring) {
            let opened = line.drop { $0 != "'" }
            let quoted = opened.dropLast(opened.reversed().prefix { $0 != "'" }.count)
            guard !quoted.dropFirst().isEmpty else { return nil }
            self.init(spelled: Swift.String(quoted))
        }

        init?(list path: Swift.String) {
            let folders = path.split(separator: "/")
            guard let place = folders.lastIndex(of: "Intermediates.noindex") else { return nil }
            let below = folders[place...].dropFirst().prefix(3)
            guard below.count == 3, let project = below.first, let target = below.last, project.hasSuffix(".build") else { return nil }
            let name =
                if target.hasSuffix("-t.build") { "\(target.dropLast(8))" } else if target.hasSuffix("-p.build") { "\(target.dropLast(8))-product" } else { "" }
            guard !name.isEmpty else { return nil }
            self.init(spelled: "'\(name)' in project '\(project.dropLast(6))'")
        }
    }
#endif
