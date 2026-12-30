#if Command
    import Fleet_Policy
    import Fleet_Source_Policy
    import Fleet_Source_Profile
    import Lint
    import Lint_Place
    import Source_Measurement
    import Source_Profile
    import Tagged
    import Testing

    @testable import Fleet

    @Suite(.tested) struct `Fleet.Source.Bundle Tests` {
        private static func controls(visibility: Swift.String?) -> [Swift.String] {
            var environment: [Swift.String: Swift.String] = [:]
            environment[Fleet.Repository.Standing.visibilityVariable] = visibility
            let baked = Fleet.Source.Bundle.bundles(environment: environment)["rule"] ?? []
            return baked.first { $0.rule.id == Lint.Rule.ID("licence file") }?.rule.controls.map(\.id.underlying) ?? []
        }

        @Test func `the bundles the linter runs in-process are those of the repository's visibility`() {
            #expect(Self.controls(visibility: "private").contains("licence file private repository"))
            #expect(!Self.controls(visibility: "public").contains("licence file private repository"))
            #expect(!Self.controls(visibility: nil).contains("licence file private repository"))
        }

        @Test func `the rules of each bundle keep their published count and profile`() {
            let policy = Fleet.Source.Policy.current
            let expected: [(Fleet.Source.Bundle, Swift.Int, Swift.String)] = [
                (.rule, 7, "25d9d728aa4caeae0eb4e012c4f4ef64405c2a0491ae3bf3a2655b97eeadcb7b"),
                (.product, 2, "3dcbcc8843dbde12b53fdc8a1b54ccbd899955eba38ceb44da79864ab4c5aba5"),
            ]
            for (bundle, count, digest) in expected {
                let rules = bundle.rules
                #expect(rules.count == count, "\(bundle): \(rules.count)")
                #expect(Set(rules).count == count)
                #expect(rules.map(\.token) == rules.map(\.token).sorted())
                #expect(
                    policy.linter(bundle: bundle, rules: rules).digest == .init(digest),
                    "\(bundle): \(policy.linter(bundle: bundle, rules: rules).digest)"
                )
            }
        }

        @Test func `the rules that run only when asked are the policy's, by name`() {
            #expect(Fleet.Source.Bundle.asked == ["sleeping test"])
        }

        @Test func `a policy without the bundle gives it no rule`() {
            Fleet.Policy.$current.withValue(.empty) {
                #expect(Fleet.Source.Bundle.rule.rules.isEmpty)
                #expect(Fleet.Source.Bundle.asked.isEmpty)
            }
        }
    }
#endif
