#if Command
    import Git
    package import JSON
    import Product_Macro
    package import Fleet

    extension Fleet.Fork {
        @Memberwise
        package struct Eval: Swift.Sendable, Swift.Hashable {
            package var subject: Fleet.Fork.Oracle.Subject
            package var baseline: Swift.String
            package var platform: Swift.String
            package var load: Fleet.Fork.Eval.Load
            package var seconds: Swift.Int
            package var measures: [Fleet.Fork.Eval.Measure]
            package var unmeasured: [Fleet.Fork.Eval.Unmeasured]
            package var unsteady: [Fleet.Fork.Eval.Unsteady] = []
        }
    }

    extension Fleet.Fork.Eval {
        package var gaps: [Fleet.Fork.Eval.Measure] {
            measures.filter { $0.metric.judged && $0.factor > Self.noise }
                .sorted { ($1.factor, $0.suite, $0.metric.rawValue) < ($0.factor, $1.suite, $1.metric.rawValue) }
        }

        package var json: JSON {
            .object([
                ("repository", .string(subject.repository.description)),
                ("sha", .string(subject.revision.description)),
                ("upstream", .string(subject.upstream)),
                ("matches", .string(subject.matches)),
                ("baseline", .string(baseline)),
                ("platform", .string(platform)),
                ("load", .string(load.rawValue)),
                ("seconds", .number(seconds)),
                ("measures", .array(measures.map(\.json))),
                ("unmeasured", .array((unmeasured + unsteady.map(\.unmeasured)).map(\.json))),
            ])
        }

        package static let noise = 1_050
    }
#endif
