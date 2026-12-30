#if Command
    import Fleet
    import Fleet_Repository_Policy
    import Testing

    extension Fleet.Repository.Policy.Claim {
        @Suite
        struct Test {
            @Test(arguments: [
                "A NIST-validated implementation.",
                "Certified by ISO.",
                "The official Stripe client.",
                "An HTTP client approved by the IETF.",
            ])
            func `a claim beside a body's or company's name is a finding`(text: Swift.String) {
                #expect(Fleet.Repository.Policy.Claim.found(in: text).count == 1)
            }

            @Test(arguments: [
                "An independent implementation of ISO 3166-1. Not affiliated with, endorsed by or certified by ISO.",
                "An unofficial Stripe client.",
                "Implements FIPS 180-4, designed to meet the requirements of NIST.",
                "The official name of the country.",
                "```\ncertified by ISO\n```",
            ])
            func `what says no claim holds`(text: Swift.String) {
                #expect(Fleet.Repository.Policy.Claim.found(in: text).isEmpty)
            }

            @Test
            func `a claim reaches three words to either side, and names the first body there`() {
                #expect(Fleet.Repository.Policy.Claim.found(in: "official a b ISO") == ["official beside ISO"])
                #expect(Fleet.Repository.Policy.Claim.found(in: "official a b c ISO").isEmpty)
                #expect(Fleet.Repository.Policy.Claim.found(in: "NIST a b official ISO") == ["official beside NIST"])
                #expect(Fleet.Repository.Policy.Claim.found(in: "NIST a b c official").isEmpty)
            }
        }
    }
#endif
