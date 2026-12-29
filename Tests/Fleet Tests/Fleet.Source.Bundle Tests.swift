#if Command
    import Git
    import Fleet_Source_Profile
    import Source_Linter
    import Testing

    @testable import Fleet

    private func licenceControls(visibility: Swift.String?) -> [Swift.String] {
        var environment: [Swift.String: Swift.String] = [:]
        environment[Fleet.Repository.Standing.visibilityVariable] = visibility
        let baked = Fleet.Source.Bundle.bundles(environment: environment)["rule"] ?? []
        return baked.first { $0.rule.id == Lint.Rule.ID("agpl license") }?.rule.controls.map(\.id.underlying) ?? []
    }

    @Test(.tested)
    func `the bundles the linter runs in-process are those of the repository's visibility`() {
        #expect(licenceControls(visibility: "private").contains("agpl license private repository"))
        #expect(!licenceControls(visibility: "public").contains("agpl license private repository"))
        #expect(!licenceControls(visibility: nil).contains("agpl license private repository"))
    }
#endif
