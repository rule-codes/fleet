#if Command
    package import Fleet

    extension Fleet.Readme {
        package static let start: Swift.String = "## Start"

        package static let starting: Swift.String = "Tests/Fixtures/Start.md"

        package static func start(of source: Swift.String) throws(Fleet.Error) -> Swift.String? {
            let body = source.split(separator: "\n", omittingEmptySubsequences: false)
                .drop { $0.allSatisfy { $0 == " " } }
            var fence = Fleet.Readme.Fence()
            for line in body where !fence.holds(line) && (line.hasPrefix("# ") || line.hasPrefix("## ")) {
                throw .configuration("\(starting) holds the heading \(line); it holds what stands under \(start), so its headings begin at ###")
            }
            let text = body.trimmingSuffix { $0.allSatisfy { $0 == " " } }
            return text.isEmpty ? nil : start + "\n\n" + text.joined(separator: "\n")
        }

        package static func start(in readme: Swift.String?) -> Swift.String? {
            section(titled: start, in: readme)
        }

        static func section(titled title: Swift.String, in readme: Swift.String?) -> Swift.String? {
            var kept: [Substring] = []
            var inside = false
            var fence = Fleet.Readme.Fence()
            for line in (readme ?? "").split(separator: "\n", omittingEmptySubsequences: false) {
                if !fence.holds(line), line.hasPrefix("## ") { inside = line.trimmingSuffix(while: { $0 == " " }) == title }
                if inside { kept.append(line) }
            }
            let text = kept.trimmingSuffix { $0.allSatisfy { $0 == " " } }
            return text.isEmpty ? nil : text.joined(separator: "\n")
        }
    }
#endif
