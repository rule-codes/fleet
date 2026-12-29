#if Command
    import Git
    import Fleet
    import Fleet_Source_Policy
    import Fleet_Source_Profile
    import Source_Profile
    import Testing

    extension Fleet.Source.Bundle {
        @Suite(.tested)
        struct Test {
            @Test(.tested)
            func `the rules of each bundle keep their published count and profile`() {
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
        }
    }
#endif
