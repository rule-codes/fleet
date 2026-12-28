#if Command
    package import Lint
    internal import Lint_Engine
    package import Lint_Place
    internal import Linter_Product_Rules
    internal import Linter_Rule_Rules
    package import Fleet
    package import Fleet_Source_Policy
    package import Source_Measurement

    extension Fleet::Fleet.Source.Bundle {
        package var configurations: [Lint.Rule.Configuration] {
            switch self {
            case .rule: Lint.Rule.Bundle.rule
            case .product: Lint.Rule.Bundle.product
            }
        }

        package static var asked: Swift.Set<Swift.String> {
            Swift.Set(Lint.Rule.Bundle.asked.map(\.underlying))
        }

        package static func bundles(
            environment: [Swift.String: Swift.String]
        ) -> [Lint.Rule.Bundle.Baked: [Lint.Rule.Configuration]] {
            let standing = Fleet::Fleet.Repository.Standing(environment: { environment[$0] })
            let repository = environment[Fleet::Fleet.Repository.Coordinate.variable]
                .flatMap { Fleet.Repository.Slug($0) }
                .flatMap { Fleet::Fleet.Repository.Coordinate($0, kind: Fleet::Fleet.Kind(name: standing.kind)) }
            func located(_ bundle: Self) -> [Lint.Rule.Configuration] {
                bundle.configurations.located(in: repository, standing: standing)
            }
            return [
                "rule": located(.rule),
                "product": located(.product),
            ]
        }

        package var rules: [Fleet::Fleet.Source.Check.ID] {
            configurations.map(\.rule.id.underlying).sorted().map {
                .init(engine: .init("swift-linter"), token: $0)
            }
        }
    }
#endif
