#if Command
    internal import Fleet

    extension Fleet.Readme {
        package static let start: Swift.String = "## Start"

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
