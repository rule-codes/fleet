#if Command
    internal import JSON
    internal import Product_Macro
    package import Fleet

    extension Fleet.Sweep.Lint {
        @Memberwise
        package struct Count: Swift.Sendable, Swift.Hashable {
            package var tool: Swift.String
            package var rule: Swift.String
            package var severity: Swift.String
            package var findings: Swift.Int
        }
    }

    extension Fleet.Sweep.Lint.Count {

        package static func == (lhs: Fleet.Sweep.Lint.Count, rhs: Fleet.Sweep.Lint.Count) -> Swift.Bool {
            lhs.tool == rhs.tool && lhs.rule == rhs.rule && lhs.severity == rhs.severity
        }

        package func hash(into hasher: inout Swift.Hasher) {
            hasher.combine(tool)
            hasher.combine(rule)
            hasher.combine(severity)
        }
    }
#endif
