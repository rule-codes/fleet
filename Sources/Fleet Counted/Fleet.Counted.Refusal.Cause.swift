#if Command
    internal import Fleet

    extension Fleet.Counted.Refusal {
        package enum Cause: Swift.String, Sendable, Hashable {
            case hand = "count by hand"
            case tool = "tool failed"
            case written = "written call failed"
        }
    }

    extension Fleet.Counted.Refusal.Cause {
        package init(reason: Swift.String) {
            let tool: Swift.Set<Swift.String> = [
                Fleet.Counted.Refusal.unprinted, Fleet.Counted.Refusal.refused, Fleet.Counted.Refusal.stopped, Fleet.Counted.Refusal.unlinked,
            ]
            let written: Swift.Set<Swift.String> = [Fleet.Counted.Refusal.silent, Fleet.Counted.Refusal.unbuilt]
            self = tool.contains(reason) ? .tool : written.contains(reason) ? .written : .hand
        }
    }

    extension Fleet.Counted.Refusal.Cause: Swift.CustomStringConvertible {
        package var description: Swift.String { rawValue }
    }
#endif
