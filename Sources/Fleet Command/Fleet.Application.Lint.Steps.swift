#if Command
    import Environment
    import Git
    import Fleet
    import Fleet_Source
    import Lint_Check_Report

    extension Fleet.Application.Lint {
        struct Steps: Sendable {
            var prepare: @Sendable (Setting) -> () async throws(Fleet::Fleet.Error) -> Prepared
            var rules: @Sendable (Setting) -> ([Fleet::Fleet.Source.Kind], Swift.Bool) async throws(Fleet::Fleet.Error) -> Swift.String
            var mend: @Sendable (Setting) -> (Prepared, [Git.Path], Swift.Set<Git.Path>?, Swift.Set<Swift.String>) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Source.Repaired
            var repair: @Sendable (Setting) -> (Prepared, Swift.Set<Git.Path>?) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Source.Repaired
            var measure: @Sendable (Setting) -> (Prepared, Swift.Set<Git.Path>?) async throws(Fleet::Fleet.Error) -> Lint_Place::Lint.Check.Report
            var conformances: @Sendable (_ root: Swift.String, _ files: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String
            var compare: @Sendable (Setting) -> (Lint_Place::Lint.Check.Report, Prepared, _ keeping: Swift.Bool) async throws(Fleet::Fleet.Error) -> (failing: [Swift.String], notes: [Swift.String])
        }
    }

    extension Fleet.Application.Lint.Steps {
        typealias Prepared = Fleet.Application.Lint.Setting.Prepared

        static let pinned = Self(
            prepare: Fleet.Application.Lint.Setting.prepared,
            rules: Fleet.Application.Lint.Setting.rules,
            mend: Fleet.Application.Lint.Setting.mended,
            repair: Fleet.Application.Lint.Setting.repaired,
            measure: Fleet.Application.Lint.Setting.measured,
            conformances: Fleet.Application.Lint.Conformed.asking(Swift.CommandLine.arguments.first, in: Environment.read("PATH")),
            compare: Fleet.Application.Lint.Setting.overruns
        )
    }
#endif
