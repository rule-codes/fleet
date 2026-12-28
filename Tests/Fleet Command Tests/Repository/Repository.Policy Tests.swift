#if Command
    import NIST_FIPS_180
    public import Fleet
    import Fleet_Command
    import Fleet_Repository_Policy
    import Testing

    extension Fleet.Repository.Policy {
        @Suite
        struct Test {
            @Test
            func `eligibility fixtures`() throws {
                let url = try #require(Resources.url(forResource: "eligibility", withExtension: "json"))
                let fixtures = try Resources.decode([Fixture].self, contentsOf: url)

                #expect(fixtures.count == 9)
                for fixture in fixtures {
                    let state = fixture.pvr.flatMap(Fleet.Repository.Policy.Reporting.init(rawValue:))
                    let decision = Fleet.Repository.Policy.decision(
                        for: fixture.repository,
                        manifestKind: fixture.manifestKind,
                        vulnerabilityReporting: state
                    )
                    #expect(render(decision) == fixture.decision, "\(fixture.name)")
                }
            }

            private func render(_ decision: Fleet.Repository.Policy.Decision) -> String {
                switch decision {
                case .excluded(let reason): reason.rawValue
                case .converged: "converged"
                case .enable: "enable"
                }
            }

            private struct Fixture: Decodable {
                let name: String
                let repository: Fleet.Repository.Policy.Repository
                let manifestKind: String?
                let pvr: String?
                let decision: String

                enum CodingKeys: String, CodingKey {
                    case name
                    case repository
                    case manifestKind = "manifest_kind"
                    case pvr
                    case decision
                }
            }
        }
    }
#endif
