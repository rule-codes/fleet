#if Command
    internal import Fleet

    extension Fleet.Readme {
        package enum Kept: Swift.String, Sendable, Hashable, CaseIterable {
            case start = "## Start"
            case leftOut = "## Left out"
            case notice = "## Notice"
        }
    }

    extension Fleet.Readme.Kept {
        var reason: Swift.String {
            switch self {
            case .start: "how a newcomer starts stays stated"
            case .leftOut: "what a package leaves out stays stated"
            case .notice: "a third-party licence notice stays"
            }
        }

        package func section(in readme: Swift.String?) -> Swift.String? {
            var kept: [Substring] = []
            var inside = false
            var fence = Fleet.Readme.Fence()
            for line in (readme ?? "").split(separator: "\n", omittingEmptySubsequences: false) {
                if !fence.holds(line), line.hasPrefix("## ") { inside = line.trimmingSuffix(while: { $0 == " " }) == rawValue }
                if inside { kept.append(line) }
            }
            let text = kept.trimmingSuffix { $0.allSatisfy { $0 == " " } }
            return text.isEmpty ? nil : text.joined(separator: "\n")
        }
    }
#endif
