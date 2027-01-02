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
    }
#endif
