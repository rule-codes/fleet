#if Command
    extension Rule.Source.Repair {
        package struct Refusal: Sendable {
            package let reason: Rule::Rule.Source.Reason

            package init(_ reason: Rule::Rule.Source.Reason) { self.reason = reason }
        }
    }
#endif
