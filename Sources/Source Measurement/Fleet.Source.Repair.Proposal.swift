#if Command
    extension Fleet.Source.Repair {
        package struct Proposal: Sendable {
            package let edits: [Edit]
            package let refusals: [Fleet::Fleet.Source.Reason]

            package init(edits: [Edit], refusals: [Fleet::Fleet.Source.Reason] = []) {
                self.edits = edits
                self.refusals = refusals
            }
        }
    }
#endif
