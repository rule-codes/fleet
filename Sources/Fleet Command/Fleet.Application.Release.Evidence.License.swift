#if Command
    import File_System
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Release.Evidence {
        struct License: Swift.Sendable, Swift.Equatable {
            let identifier: Swift.String
            let comment: Swift.String
        }
    }

    extension Fleet.Application.Release.Evidence.License {
        static let files = ["LICENSE.md", "LICENSE", "LICENSE.txt", "COPYING"]

        init(of checkout: Swift.String) throws(Fleet::Fleet.Error) {
            var found: [(file: Swift.String, text: Swift.String)] = []
            for file in Self.files {
                let path = try Fleet.Application.Compose.path("\(checkout)/\(file)")
                guard File.System.Stat.exists(at: path) else { continue }
                found.append((file, try Fleet::Fleet.Composition.text(at: path)))
            }
            guard let first = found.first else {
                self.init(identifier: "NOASSERTION", comment: "no licence file at the root of the package was read")
                return
            }
            let identifier = Self.identifier(in: first.text) ?? "NOASSERTION"
            let commercial = File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(checkout)/LICENSE-COMMERCIAL.md"))
            let offered = commercial ? "; a commercial licence is offered too, in LICENSE-COMMERCIAL.md" : ""
            self.init(identifier: identifier, comment: "read from the words of \(first.file)\(offered)")
        }

        static func identifier(in text: Swift.String) -> Swift.String? {
            let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
            let head = words.prefix(600)
            if head.contains("gnu affero general public license") && head.contains("version 3") { return "AGPL-3.0-only" }
            if head.contains("gnu lesser general public license") && head.contains("version 3") { return "LGPL-3.0-only" }
            if head.contains("gnu general public license") && head.contains("version 3") { return "GPL-3.0-only" }
            if head.contains("gnu general public license") && head.contains("version 2") { return "GPL-2.0-only" }
            if head.contains("apache license") && head.contains("version 2.0") {
                return words.contains("runtime library exception") ? "Apache-2.0 WITH Swift-exception" : "Apache-2.0"
            }
            if head.contains("mozilla public license") && head.contains("2.0") { return "MPL-2.0" }
            if words.contains("permission is hereby granted, free of charge") { return "MIT" }
            if words.contains("redistribution and use in source and binary forms") {
                return words.contains("neither the name") ? "BSD-3-Clause" : "BSD-2-Clause"
            }
            return nil
        }
    }
#endif
