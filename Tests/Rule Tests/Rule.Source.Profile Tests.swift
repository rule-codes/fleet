#if Command
    import Git
    import Rule
    import Rule_Source_Policy
    import Rule_Source_Profile
    import Source_Profile
    import Testing

    extension Rule.Source.Bundle {
        @Suite
        struct Test {
            @Test
            func `the rules of each bundle keep their published count and profile`() {
                let policy = Rule.Source.Policy.current
                let expected: [(Rule.Source.Bundle, Swift.Int, Swift.String)] = [
                    (.rule, 203, "46fdab55e82afd03b9eabac667e0552d3df1d6d7e84708a749931bf651bfe793"),
                    (.product, 286, "3f28da70175c79f7b6a9284f35c394dd7434cb9cd664007fa85cef47bf9f0bd5"),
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
        }
    }
#endif
