#if Command
    import Product_Macro
    package import Fleet

    extension Fleet.Fork {
        @Memberwise
        package struct Closure: Swift.Sendable, Swift.Hashable {
            package var upstream: Upstream
            package var entries: [Entry]
        }
    }

    extension Fleet.Fork.Closure {
        package static let replaced: [Swift.String: Swift.String] = [
            "swift-syntax": "coupled to the toolchain",
            "swift-foundation": "coupled to the toolchain",
            "swift-testing": "coupled to the toolchain",
            "swift-docc": "coupled to the toolchain",
            "swift-docc-plugin": "a tool, coupled to the toolchain's swift-docc",
        ]

        package static let kept: [Swift.String: Swift.String] = [
            "apple/swift-crypto": "a fork would only keep Apple's code and BoringSSL, so forks take Apple's own",
            "apple/swift-certificates": "a fork would only keep Apple's code, so forks take Apple's own",
        ]

        package static func reason(_ upstream: Upstream) -> Swift.String? { replaced[upstream.name.lowercased()] }

        package init(
            upstream: Upstream,
            noticed: Swift.Set<Upstream> = [],
            package: @escaping (Upstream) -> Package?,
            fork: @escaping (Upstream) -> Swift.String?
        ) {
            var search = Search(root: upstream, stated: noticed, package: package, fork: fork)
            search.settle(upstream)
            var entries: [Entry] = []
            let used = search.order.compactMap { node in search.uses[node].map { (node, $0) } }
            for (node, use) in used {
                let standing: Standing
                if let reason = Self.reason(node) {
                    standing = .replaced(reason)
                } else if search.read(node) == nil {
                    standing = .unread
                } else {
                    switch use {
                    case .inner: standing = .removed
                    case .tests: standing = fork(node).map(Standing.forked) ?? .original

                    case .noticed:
                        let kept = fork(node) == nil ? Self.kept[node.repository.description.lowercased()] : nil
                        standing = kept.map(Standing.kept) ?? fork(node).map(Standing.forked) ?? .wanted

                    case .brought(let by, _): standing = .kept("which \(by.repository) brings in")

                    case .tested, .bringing: standing = fork(node).map(Standing.forked) ?? .wanted
                    }
                }
                let licence = search.read(node)?.licence
                let refusal = standing == .wanted ? licence.flatMap { Fleet.Fork.Licence(text: $0).refusal } : nil
                entries.append(
                    Entry(upstream: node, use: use, standing: refusal.map { .ruled(out: $0) } ?? standing, fork: node.fork(under: licence))
                )
            }
            self.init(upstream: upstream, entries: entries)
        }

        package static func forks(in inventory: Fleet.Inventory) -> [Upstream: Swift.String] {
            var forks: [Upstream: Swift.String] = [:]
            for row in inventory.forks {
                guard let upstream = row.upstream.flatMap(Upstream.init), forks[upstream] == nil else { continue }
                forks[upstream] = row.repository.description
            }
            return forks
        }

        package var wanted: [Entry] {
            entries.filter { $0.standing == .wanted || $0.standing == .unread } + ruled
        }

        package var ruled: [Entry] {
            entries.filter { if case .ruled = $0.standing { true } else { false } }
        }

        package var report: Swift.String {
            var lines = ["rule codes fork closure: \(upstream.address)"]
            for (index, entry) in entries.enumerated() {
                lines.append("\(index + 1). \(entry.line)")
            }
            func count(_ holds: (Standing) -> Swift.Bool) -> Swift.Int { entries.count { holds($0.standing) } }
            lines.append(
                "rule codes fork closure: \(entries.count) packages beneath \(upstream.repository): "
                    + "\(count { $0 == .wanted }) to fork, "
                    + "\(count { if case .forked = $0 { true } else { false } }) forked, "
                    + "\(count { $0 == .removed }) to take out, "
                    + "\(count { $0 == .original }) original in tests, "
                    + "\(count { if case .kept = $0 { true } else { false } }) kept as the original, "
                    + "\(count { if case .replaced = $0 { true } else { false } }) not forked, "
                    + "\(count { $0 == .unread }) not judged"
            )
            if !ruled.isEmpty {
                let named = ruled.map(\.upstream.repository.description).joined(separator: ", ")
                lines.append(
                    "rule codes fork closure: \(upstream.repository) does not qualify: its users can notice \(named), which F1 rules out; "
                        + "record it in the issue and take the next upstream"
                )
            }
            return lines.joined(separator: "\n")
        }
    }

    extension Fleet.Fork.Closure {
        static func calls(in manifest: Swift.String) -> [(name: Swift.String, arguments: Swift.ArraySlice<Swift.Character>)] {
            var rest = Swift.ArraySlice(Self.uncommented(manifest))
            var found: [(name: Swift.String, arguments: Swift.ArraySlice<Swift.Character>)] = []
            while !rest.isEmpty {
                if let call = Self.calls.first(where: { rest.starts(with: $0) }), let arguments = Self.arguments(rest.dropFirst(call.count)) {
                    found.append((call, arguments))
                    rest = rest.dropFirst(call.count).dropFirst(arguments.count)
                }
                rest = rest.dropFirst()
            }
            return found
        }

        package static func edges(in manifest: Swift.String) -> [Edge] {
            var dependencies: [(upstream: Upstream, names: Swift.Set<Swift.String>)] = []
            var named: [Swift.String: Swift.Bool] = [:]
            for (call, arguments) in Self.calls(in: manifest) {
                if call == ".package(" {
                    if let address = Self.literal(after: "url:", in: arguments).first, let upstream = Upstream(address) {
                        var names: Swift.Set<Swift.String> = [upstream.name.lowercased()]
                        if let name = Self.literal(after: "name:", in: arguments).first { names.insert(name.lowercased()) }
                        if !dependencies.contains(where: { $0.upstream == upstream }) {
                            dependencies.append((upstream, names))
                        }
                    }
                } else {
                    let test = call == ".testTarget("
                    for name in Self.literal(after: "package:", in: arguments) {
                        named[name.lowercased(), default: false] = named[name.lowercased(), default: false] || !test
                    }
                }
            }
            return dependencies.map { dependency in
                let library = dependency.names.contains { named[$0] == true }
                return Edge(upstream: dependency.upstream, need: library ? .library : .tests)
            }
        }

        static let calls = [
            ".package(", ".testTarget(", ".target(", ".executableTarget(", ".macro(", ".plugin(", ".systemLibrary(", ".binaryTarget(",
        ]

        static func arguments(_ text: Swift.ArraySlice<Swift.Character>) -> Swift.ArraySlice<Swift.Character>? {
            var open: [Swift.Character] = ["("]
            var quoted = false
            var escaped = false
            let arguments = text.prefix { character in
                if escaped {
                    escaped = false
                } else if quoted {
                    escaped = character == "\\"
                    quoted = character != "\""
                } else if character == "\"" {
                    quoted = true
                } else if character == "(" {
                    open.append(character)
                } else if character == ")" {
                    _ = open.popLast()
                }
                return !open.isEmpty
            }
            return open.isEmpty ? arguments : nil
        }

        static func literal(after label: Swift.String, in text: Swift.ArraySlice<Swift.Character>) -> [Swift.String] {
            var rest = text
            var found: [Swift.String] = []
            var inWord = false
            while let character = rest.first {
                guard !inWord, rest.starts(with: label) else {
                    inWord = Self.word(character)
                    rest = rest.dropFirst()
                    continue
                }
                rest = rest.dropFirst(label.count).drop(while: \.isWhitespace)
                if rest.first == "\"" {
                    let value = rest.dropFirst().prefix { $0 != "\"" }
                    found.append(Swift.String(value))
                    rest = rest.dropFirst().dropFirst(value.count)
                }
            }
            return found
        }

        static func word(_ character: Swift.Character) -> Swift.Bool {
            character.isLetter || character.isNumber || character == "_"
        }

        static func uncommented(_ text: Swift.String) -> Swift.String {
            var rest = text[...]
            var result = ""
            var quoted = false
            while let character = rest.popFirst() {
                if !quoted, character == "/", rest.first == "/" {
                    rest = rest.drop { $0 != "\n" }
                    continue
                }
                if !quoted, character == "/", rest.first == "*" {
                    rest = rest.dropFirst()
                    if let end = rest.firstRange(of: "*/") { rest = rest[end.upperBound...] } else { rest = "" }
                    continue
                }
                result.append(character)
                if character == "\"" {
                    quoted = !quoted
                } else if quoted, character == "\\", let next = rest.popFirst() {
                    result.append(next)
                }
            }
            return result
        }
    }
#endif
