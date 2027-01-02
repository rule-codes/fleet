#if Command
    internal import Fleet

    extension Fleet.Fork {
        package enum Licence: Swift.Sendable, Swift.Hashable {
            case qualifying(Swift.String)
            case refused(Swift.String)
            case custom(Swift.String)
            case absent
        }
    }

    extension Fleet.Fork.Licence {
        package init(text: Swift.String?) {
            let words = (text ?? "").lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !words.isEmpty else {
                self = .absent
                return
            }
            func holds(_ parts: Swift.String...) -> Swift.Bool { parts.allSatisfy { words.contains($0) } }
            let isMozilla = holds("mozilla public license")
            let copyleft = isMozilla ? nil : Self.copyleft.first { words.contains($0.sign) }?.name
            let permissive = Self.permissive.filter { $0.signs.allSatisfy { words.contains($0) } }.map(\.name)
            if isMozilla {
                self = .custom(holds("version 2.0") ? "MPL 2.0" : "MPL")
            } else if holds("commons clause") {
                self = .custom("a licence with the Commons Clause")
            } else if let copyleft {
                self = permissive.isEmpty ? .refused(copyleft) : .custom("\(permissive.joined(separator: ", ")) beside \(copyleft)")
            } else {
                self = permissive.isEmpty ? .custom("a custom text") : .qualifying(permissive.joined(separator: ", "))
            }
        }

        private static let copyleft: [(name: Swift.String, sign: Swift.String)] = [
            ("AGPL", "gnu affero general public license"),
            ("LGPL", "gnu lesser general public license"),
            ("LGPL", "gnu library general public license"),
            ("GPL", "gnu general public license"),
        ]

        private static let permissive: [(name: Swift.String, signs: [Swift.String])] = [
            ("MIT", ["permission is hereby granted, free of charge, to any person obtaining a copy", "the above copyright notice and this permission notice"]),
            ("Apache 2.0", ["apache license", "version 2.0"]),
            ("BSD", ["redistributions of source code must retain", "redistributions in binary form must reproduce"]),
            ("ISC", ["permission to use, copy, modify, and", "distribute this software for any purpose with or without fee is hereby granted, provided that"]),
            ("zlib", ["altered source versions must be plainly marked", "the origin of this software must not be misrepresented"]),
            ("Unlicense", ["this is free and unencumbered software released into the public domain"]),
            ("CC0", ["cc0 1.0 universal"]),
        ]

        package var refusal: Swift.String? {
            switch self {
            case .qualifying: nil
            case .refused(let name): "its licence is \(name), which is never forked (F1)"
            case .absent: "it has no licence, and a package without one is never forked (F1)"
            case .custom(let name): "its licence is \(name), which does not qualify by itself (F1): read it in full, and ask the owner with what it demands"
            }
        }
    }
#endif
