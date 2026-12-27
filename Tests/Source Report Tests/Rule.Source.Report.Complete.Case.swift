#if Command
    import Source_Measurement
    import Source_Report
    import Testing

    extension Rule.Source.Report.Complete {
        struct Case: Sendable {
            let name: Swift.String
            let error: Rule::Rule.Source.Report.Complete.Error?
            let change: @Sendable (inout Rule::Rule.Source.Report.Fixture) -> Swift.Void

            init(_ name: Swift.String, _ error: Rule::Rule.Source.Report.Complete.Error?, _ change: @escaping @Sendable (inout Rule::Rule.Source.Report.Fixture) -> Swift.Void) {
                self.name = name
                self.error = error
                self.change = change
            }
        }
    }

    extension Rule.Source.Report.Complete.Case: Testing.CustomTestStringConvertible {
        var testDescription: Swift.String { name }

        var fault: Rule::Rule.Source.Report.Complete.Error? {
            var fixture = Rule::Rule.Source.Report.Fixture()
            change(&fixture)
            return fixture.fault
        }
    }
#endif
