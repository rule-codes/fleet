#if Command
    package import Lint
    package import Lint_Place
    package import Fleet
    internal import Fleet_Policy
    package import Fleet_Source_Policy
    package import Source_Measurement

    extension Fleet::Fleet.Source.Bundle {
        package var configurations: [Lint.Rule.Configuration] {
            Fleet::Fleet.Policy.current.bundles { _ in nil }[.init(rawValue)] ?? []
        }

        package static var asked: Swift.Set<Swift.String> {
            Swift.Set(Fleet::Fleet.Policy.current.asked.map(\.underlying))
        }

        package static func bundles(
            environment: [Swift.String: Swift.String]
        ) -> [Lint.Rule.Bundle.Baked: [Lint.Rule.Configuration]] {
            Fleet::Fleet.Policy.current.bundles { environment[$0] }
        }

        package var rules: [Fleet::Fleet.Source.Check.ID] {
            configurations.map(\.rule.id.underlying).sorted().map {
                .init(engine: .init("swift-linter"), token: $0)
            }
        }
    }
#endif
