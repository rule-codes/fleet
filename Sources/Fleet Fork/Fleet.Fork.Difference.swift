#if Command
    import Git
    package import JSON
    import Path
    package import Fleet

    extension Fleet.Fork {
        package struct Difference: Swift.Sendable, Swift.Hashable {
            package var kind: Kind?
            package var subject: Swift.String
            package var number: Swift.Int
            package var text: Swift.String
            package var platform: Platform?
            package var fault: Fault?
            package var held: Swift.Int?

            package init(
                kind: Kind?,
                subject: Swift.String = "",
                number: Swift.Int,
                text: Swift.String,
                platform: Platform? = nil,
                fault: Fault? = nil
            ) {
                self.kind = kind
                self.subject = subject
                self.number = number
                self.text = text
                self.platform = platform
                self.fault = fault
            }
        }
    }

    extension Fleet.Fork.Difference {
        package init(stated text: Swift.String, number: Swift.Int) {
            let word = text.prefix { $0 != " " }
            self.init(kind: nil, number: number, text: text, fault: .kind(Swift.String(word)))
            let rest = text.dropFirst(word.count + 1)
            guard rest.hasPrefix("`") else { return }
            let inside = rest.dropFirst()
            guard let close = inside.firstIndex(of: "`"), close > inside.startIndex else { return }
            let subject = Swift.String(inside[..<close])
            let after = inside[inside.index(after: close)...]
            self.subject = subject
            guard let kind = Kind(rawValue: Swift.String(word)) else { return }
            self.kind = kind
            fault = nil
            var stated = after
            if after.hasPrefix(" on ") {
                let name = Swift.String(after.dropFirst(4).prefix { $0.isLetter || $0.isNumber })
                platform = Platform(name)
                if platform == nil { fault = .platform(name) }
                stated = after.dropFirst(4 + name.count)
            }
            guard kind == .allocates, fault == nil else { return }
            held = Self.held(stated)
            if held == nil { fault = .counts }
        }

        private static func held(_ text: Swift.Substring) -> Swift.Int? {
            var rest = text
            func take(_ word: Swift.String) -> Swift.Bool {
                guard rest.hasPrefix(word) else { return false }
                rest = rest.dropFirst(word.count)
                return true
            }
            func number() -> Swift.Int? {
                let digits = rest.prefix { $0.isNumber }
                rest = rest.dropFirst(digits.count)
                return Swift.Int(digits)
            }
            guard take(": "), let held = number(), take(" against "), number() != nil, take(": "), !rest.allSatisfy(\.isWhitespace) else {
                return nil
            }
            return held
        }

        package func holds(on platform: Platform) -> Swift.Bool {
            fault == nil && (self.platform == nil || self.platform == platform)
        }

        package static func subjects(of gap: Fleet.Fork.Oracle.Gap) -> [Swift.String]? {
            switch gap.kind {
            case .target: [gap.symbol]
            case .compile: gap.file.map { [$0.string] + heads(of: $0.string, before: "/") } ?? []
            case .test: [gap.symbol] + heads(of: gap.symbol, before: ".")
            case .run: nil
            }
        }

        package static func subjects(of gap: Fleet.Fork.Surface.Gap) -> [Swift.String]? {
            [gap.symbol, "\(gap.module).\(gap.symbol)", "\(gap.module).*"]
        }

        private static func heads(of text: Swift.String, before separator: Swift.Character) -> [Swift.String] {
            var heads: [Swift.String] = []
            var head = ""
            for character in text {
                if character == separator { heads.append(head) }
                head.append(character)
            }
            return heads
        }

        package var place: Swift.String {
            "difference \(number) in rule.codes' inventory"
        }

        package var message: Swift.String {
            if let fault { return "\(place): \(fault.message): \(text)" }
            guard let kind else { return "\(place): \(text)" }
            var side = ""
            if let platform { side = " on \(platform.rawValue)" }
            return "\(place): it lists \(kind.rawValue) `\(subject)`\(side), and the tool finds no such gap"
        }

        package func json(of subject: Fleet.Fork.Oracle.Subject) -> JSON {
            .object([
                ("repository", .string(subject.repository.description)),
                ("revision", .string(subject.revision.description)),
                ("upstream", .string(subject.upstream)),
                ("matches", .string(subject.matches)),
                ("tag", .string(subject.tag)),
                ("kind", .string(fault == nil ? "listed" : "unread")),
                ("listed", .string(kind?.rawValue ?? "")),
                ("symbol", .string(self.subject)),
                ("line", .number(number)),
                ("message", .string(message)),
            ])
        }
    }
#endif
