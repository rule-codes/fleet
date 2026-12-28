#if Command
    package import Fleet
    package import Source_Report

    extension Fleet.CI.Command.Source {
        package enum Policy: Swift.String, Sendable, CaseIterable {
            case advisory
            case strict
        }
    }

    extension Fleet.CI.Command.Source.Policy {

        package func code(
            status: Fleet::Fleet.Source.Report.Status,
            errors: Swift.Bool
        ) -> Swift.Int32 {
            switch (status, self) {
            case (.unmeasured, _): status.code
            case (_, .advisory): Fleet::Fleet.Source.Report.Status.clean.code
            case (_, .strict): errors ? Fleet::Fleet.Source.Report.Status.findings.code : Fleet::Fleet.Source.Report.Status.clean.code
            }
        }
    }
#endif
