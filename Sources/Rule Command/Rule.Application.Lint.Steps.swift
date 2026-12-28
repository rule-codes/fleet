#if Command
    import Git
    import Rule
    import Rule_Source
    import Source_Report

    extension Rule.Application.Lint {
        struct Steps: Sendable {
            var prepare: @Sendable (Setting) -> () async throws(Rule::Rule.Error) -> Prepared
            var rules: @Sendable (Setting) -> ([Rule::Rule.Source.Kind], Swift.Bool) async throws(Rule::Rule.Error) -> Swift.String
            var mend: @Sendable (Setting) -> (Prepared, [Git.Path], Swift.Set<Git.Path>?, Swift.Set<Swift.String>) async throws(Rule::Rule.Error) -> Rule::Rule.Source.Repaired
            var repair: @Sendable (Setting) -> (Prepared, Swift.Set<Git.Path>?) async throws(Rule::Rule.Error) -> Rule::Rule.Source.Repaired
            var measure: @Sendable (Setting) -> (Prepared, Swift.Set<Git.Path>?) async throws(Rule::Rule.Error) -> Rule::Rule.Source.Report
            var compare: @Sendable (Setting) -> (Rule::Rule.Source.Report, Prepared, _ keeping: Swift.Bool) async throws(Rule::Rule.Error) -> (failing: [Swift.String], notes: [Swift.String])
        }
    }

    extension Rule.Application.Lint.Steps {
        typealias Prepared = Rule.Application.Lint.Setting.Prepared

        static let pinned = Self(
            prepare: Rule.Application.Lint.Setting.prepared,
            rules: Rule.Application.Lint.Setting.rules,
            mend: Rule.Application.Lint.Setting.mended,
            repair: Rule.Application.Lint.Setting.repaired,
            measure: Rule.Application.Lint.Setting.measured,
            compare: Rule.Application.Lint.Setting.overruns
        )
    }
#endif
