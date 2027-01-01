#if Command
    import Fleet
    package import Lint_Check_Report

    extension Fleet.CI.Command.Source {
        package enum Policy: Swift.String, Sendable, CaseIterable {
            case advisory
            case strict
        }
    }

    extension Fleet.CI.Command.Source.Policy {

        package func code(
            status: Lint.Check.Report.Status,
            errors: Swift.Bool
        ) -> Swift.Int32 {
            switch (status, self) {
            case (.unmeasured, _): status.code
            case (_, .advisory): Lint.Check.Report.Status.clean.code
            case (_, .strict): errors ? Lint.Check.Report.Status.findings.code : Lint.Check.Report.Status.clean.code
            }
        }
    }
#endif
