#if Command
    internal import Source
    internal import Source_Swift

    extension Source.Swift.Plan.Refusal {
        package enum Cause: Swift.String, Sendable, Hashable {
            case hand = "count by hand"
            case tool = "tool failed"
            case written = "written call failed"
        }
    }

    extension Source.Swift.Plan.Refusal.Cause {
        package init(reason: Swift.String) {
            let tool: Swift.Set<Swift.String> = [
                Source.Swift.Plan.Refusal.unprinted, Source.Swift.Plan.Refusal.refused, Source.Swift.Plan.Refusal.stopped, Source.Swift.Plan.Refusal.unlinked,
            ]
            let written: Swift.Set<Swift.String> = [Source.Swift.Plan.Refusal.silent, Source.Swift.Plan.Refusal.unbuilt]
            self = tool.contains(reason) ? .tool : written.contains(reason) ? .written : .hand
        }
    }

    extension Source.Swift.Plan.Refusal.Cause: Swift.CustomStringConvertible {
        package var description: Swift.String { rawValue }
    }
#endif
