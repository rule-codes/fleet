#if Command
    import Source_Measurement
    import Source_Report
    import Testing

    extension Fleet.Source.Report.Complete {
        struct Case: Sendable {
            let name: Swift.String
            let error: Fleet::Fleet.Source.Report.Complete.Error?
            let change: @Sendable (inout Fleet::Fleet.Source.Report.Fixture) -> Swift.Void

            init(_ name: Swift.String, _ error: Fleet::Fleet.Source.Report.Complete.Error?, _ change: @escaping @Sendable (inout Fleet::Fleet.Source.Report.Fixture) -> Swift.Void) {
                self.name = name
                self.error = error
                self.change = change
            }
        }
    }

    extension Fleet.Source.Report.Complete.Case: Testing.CustomTestStringConvertible {
        var testDescription: Swift.String { name }

        var fault: Fleet::Fleet.Source.Report.Complete.Error? {
            var fixture = Fleet::Fleet.Source.Report.Fixture()
            change(&fixture)
            return fixture.fault
        }
    }
#endif
