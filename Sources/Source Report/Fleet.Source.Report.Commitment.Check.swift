#if Command
    internal import JSON_Macros

    extension Fleet.Source.Report.Commitment {
        @Coded
        package struct Check: Equatable, Sendable {
            package let id: Fleet::Fleet.Source.Check.ID
            package let controls: [Swift.String]

            package init(id: Fleet::Fleet.Source.Check.ID, controls: [Swift.String]) {
                self.id = id
                self.controls = controls.sorted()
            }
        }
    }
#endif
