#if Command
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Fork {
        package struct Accepted: Swift.Sendable, Swift.Hashable {
            package var differences: [Difference]

            package init(differences: [Difference] = []) {
                self.differences = differences
            }
        }
    }

    extension Fleet.Fork.Accepted {
        package static let heading = "## What differs from "

        package init(readme: Swift.String) {
            var differences: [Fleet.Fork.Difference] = []
            var inside = false
            var fenced = false
            var item: (line: Swift.Int, text: Swift.String)?
            func end() {
                if let item { differences.append(Fleet.Fork.Difference(item: item.text, line: item.line)) }
                item = nil
            }
            for (index, raw) in readme.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
                let line = Swift.String(raw)
                let opens = line.hasPrefix("```")
                let code = fenced || opens
                if opens { fenced = !fenced }
                if !code, line.hasPrefix("#") {
                    end()
                    let level = line.prefix { $0 == "#" }.count
                    if level <= 2 { inside = line.hasPrefix(Self.heading) }
                    continue
                }
                guard inside else { continue }
                let trimmed = line.drop(while: \.isWhitespace)
                if trimmed.isEmpty {
                    if !code { end() }
                } else if (!code && (line.hasPrefix("- ") || line.hasPrefix("* "))) || item == nil {
                    end()
                    item = (index + 1, line)
                } else if var current = item {
                    current.text += " \(trimmed)"
                    item = current
                }
            }
            end()
            self.init(differences: differences)
        }

        package init(stated: [Swift.String]) {
            self.init(
                differences: stated.enumerated().map { index, text in
                    var difference = Fleet.Fork.Difference(item: "- \(text)", line: index + 1)
                    difference.source = .inventory
                    return difference
                }
            )
        }

        package var unchecked: [Fleet.Fork.Difference] {
            differences.filter { $0.kind == nil && $0.fault == nil }
        }

        package var faulty: [Fleet.Fork.Difference] {
            differences.filter { $0.fault != nil }
        }

        package var fallbacks: [Fleet.Fork.Difference] {
            differences.filter { $0.kind == .fallback }
        }

        package func excuses(
            _ failed: [Swift.String],
            exit code: some Swift.BinaryInteger,
            log: Swift.String,
            on platform: Fleet.Fork.Difference.Platform
        ) -> Swift.Bool {
            guard code == 1, !failed.isEmpty, Fleet.Composition.Log.completed(log) else { return false }
            let reason = Fleet.Sweep.Reason(log: log)
            guard reason.error == nil, reason.trap == nil, reason.failures <= failed.count else { return false }
            let gaps = failed.map { Fleet.Fork.Oracle.Gap(kind: .test, symbol: Fleet.Fork.Oracle.Listing.dotted($0), message: "") }
            return review(gaps, on: platform).unlisted.isEmpty
        }

        package func review(
            _ gaps: [Fleet.Fork.Oracle.Gap],
            on platform: Fleet.Fork.Difference.Platform = .current
        ) -> Fleet.Fork.Review<Fleet.Fork.Oracle.Gap> {
            Fleet.Fork.Review(
                gaps: gaps,
                differences: differences.filter { $0.kind?.oracle == true && $0.holds(on: platform) },
                kind: { Fleet.Fork.Difference.Kind($0.kind) },
                subjects: Fleet.Fork.Difference.subjects
            )
        }

        package func review(
            _ gaps: [Fleet.Fork.Input.Gap],
            on platform: Fleet.Fork.Difference.Platform = .current
        ) -> Fleet.Fork.Review<Fleet.Fork.Input.Gap> {
            Fleet.Fork.Review(
                gaps: gaps,
                differences: differences.filter { $0.kind == .input && $0.holds(on: platform) },
                kind: { _ in .input },
                subjects: { $0.cause.isEmpty ? [] : [$0.cause] }
            )
        }

        package func review(
            _ gaps: [Fleet.Fork.Surface.Gap],
            on platform: Fleet.Fork.Difference.Platform = .current
        ) -> Fleet.Fork.Review<Fleet.Fork.Surface.Gap> {
            Fleet.Fork.Review(
                gaps: gaps,
                differences: differences.filter { $0.kind?.surface == true && $0.holds(on: platform) },
                kind: { Fleet.Fork.Difference.Kind($0.kind) },
                subjects: Fleet.Fork.Difference.subjects
            )
        }
    }
#endif
