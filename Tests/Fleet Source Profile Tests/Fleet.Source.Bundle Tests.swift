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
            return baked.first { $0.rule.id == Lint.Rule.ID("agpl license") }?.rule.controls.map(\.id.underlying) ?? []
        }

        @Test func `the bundles the linter runs in-process are those of the repository's visibility`() {
            #expect(Self.controls(visibility: "private").contains("agpl license private repository"))
            #expect(!Self.controls(visibility: "public").contains("agpl license private repository"))
            #expect(!Self.controls(visibility: nil).contains("agpl license private repository"))
        }

        @Test func `the rules of each bundle keep their published count and profile`() {
            let policy = Fleet.Source.Policy.current
            let expected: [(Fleet.Source.Bundle, Swift.Int, Swift.String)] = [
                (.rule, 202, "ea7da467910af898652783468e4e52bea9f69886b54c41f0741ce4fc39001648"),
                (.product, 285, "683ad6d814eca71048d3e1139c1fd45b20a5e8df375ceec7034d0dc08851f1f5"),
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
            #expect(Fleet.Source.Bundle.asked == ["suite per file", "test run trait"])
        }

        @Test func `a policy without the bundle gives it no rule`() {
            Fleet.Policy.$current.withValue(.empty) {
                #expect(Fleet.Source.Bundle.rule.rules.isEmpty)
                #expect(Fleet.Source.Bundle.asked.isEmpty)
            }
        }
    }
#endif
