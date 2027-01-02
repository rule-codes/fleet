#if Command
    package import Fleet
    package import JSON

    extension Fleet.Fork.Eval {
        package struct Swap: Swift.Sendable, Swift.Hashable {
            package let original: Swift.String
            package let fork: Swift.String

            package init(original: Swift.String, fork: Swift.String) {
                self.original = original.hasSuffix(".git") ? Swift.String(original.dropLast(4)) : original
                self.fork = fork
            }
        }
    }

    extension Fleet.Fork.Eval.Swap {
        package static func forks(in manifest: Swift.String) -> [Swift.String] {
            let host = "https://github.com/"
            return Fleet.Fork.Eval.Harness.packages(in: manifest)
                .filter { $0.hasPrefix("\(host)\(Fleet.forks)/") }
                .map { Swift.String($0.dropFirst(host.count)) }
        }

        package static func taken(by resolved: JSON, upstream: (Swift.String) -> Swift.String?) -> [Fleet.Fork.Eval.Swap] {
            let host = "https://github.com/"
            return (resolved["pins"].array ?? []).compactMap { pin in
                guard let location = Swift.String(pin["location"] as JSON?), location.hasPrefix(host) else { return nil }
                let named = location.dropFirst(host.count)
                let slug = Swift.String(named.hasSuffix(".git") ? named.dropLast(4) : named)
                return upstream(slug).map { .init(original: $0, fork: host + slug) }
            }
        }

        package static func mirrors(_ swaps: [Fleet.Fork.Eval.Swap]) -> JSON {
            .object([
                (
                    "object",
                    .array(
                        swaps.flatMap { swap in
                            ["", ".git"].map { suffix in
                                JSON.object([("original", .string(swap.original + suffix)), ("mirror", .string(swap.fork))])
                            }
                        }
                    )
                ),
                ("version", .number(1)),
            ])
        }

        package static func swapped(_ manifest: Swift.String, _ swaps: [Fleet.Fork.Eval.Swap]) -> Swift.String {
            let named = Fleet.Fork.Eval.Harness.packages(in: manifest)
            let added = swaps.filter { !named.contains($0.fork) && !named.contains($0.original) }
            guard !added.isEmpty else { return manifest }
            let lines = added.map { "    .package(url: \($0.fork.debugDescription), branch: \"main\"),\n" }.joined()
            return "\(manifest)\npackage.dependencies += [\n\(lines)]\n"
        }
    }
#endif
