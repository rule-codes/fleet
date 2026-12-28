#if Command
    extension Fleet.Source.Repair {
        package struct Refusal: Sendable {
            package let reason: Fleet::Fleet.Source.Reason

            package init(_ reason: Fleet::Fleet.Source.Reason) { self.reason = reason }
        }
    }
#endif
