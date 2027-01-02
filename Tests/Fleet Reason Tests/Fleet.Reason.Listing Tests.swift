#if Command
    import JSON
    import Fleet
    import Fleet_Reason
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Fleet.Reason.Listing Tests` {
        static let trap = #"{"check":"traps","place":"B.swift f","digest":"b","claim":"safe","reason":"bounded","job":7}"#
        static let waiver = #"{"check":"waivers","place":"A.swift g","digest":"a","claim":"lock","reason":"one lock","job":8}"#

        static func listing(_ reasons: Swift.String...) throws -> Fleet.Reason.Listing {
            try .init(
                json: try JSON.parse(
                    #"{"repositories":[{"repository":"rule-codes/kit","known":true,"reasons":[\#(reasons.joined(separator: ","))]},{"repository":"rule-codes/gone","known":false,"reasons":[]}]}"#
                )
            )
        }

        static func held(_ listing: Fleet.Reason.Listing) throws -> Fleet.Reason.Listing.Repository {
            try #require(listing[.init(owner: "Rule-Codes", name: "Kit")])
        }

        @Test func `an answer gives each repository its reasons, whatever the capitals, and tells none from unknown and unasked`() throws {
            let listing = try Self.listing(Self.trap, Self.waiver)
            #expect(try Self.held(listing).reasons.map(\.text) == ["bounded", "one lock"])
            #expect(try Self.held(listing).reasons.map(\.writer.number) == [7, 8])
            #expect(listing[.init(owner: "rule-codes", name: "gone")]?.isKnown == false)
            let other = Fleet.Repository.Slug(owner: "rule-codes", name: "other")
            #expect(listing.lacking([.init(owner: "rule-codes", name: "kit"), other]) == [other])
        }

        @Test func `an answer written and read again is the same, with the moment it was read`() throws {
            var repository = try Self.held(try Self.listing(Self.trap))
            repository.read = "2027-01-01T00:00:00Z"
            var listing = Fleet.Reason.Listing()
            listing.insert(repository)
            let again = try Self.held(try .init(json: listing.json))
            #expect(again.reasons == repository.reasons && again.read == "2027-01-01T00:00:00Z" && again.isKnown)
        }

        @Test func `a claim this rule does not know is passed over, and an entry that misses a part is refused`() throws {
            #expect(try Self.held(try Self.listing(#"{"place":"p","digest":"a","claim":"later","reason":"r","job":1}"#)).reasons.isEmpty)
            #expect(throws: Fleet.Error.self) { try Self.listing(#"{"place":"p","claim":"safe","reason":"r","job":1}"#) }
            #expect(throws: Fleet.Error.self) { try Fleet.Reason.Listing(json: try JSON.parse(#"{"repositories":[{"repository":"rule-codes/kit","reasons":[]}]}"#)) }
            #expect(throws: Fleet.Error.self) { try Fleet.Reason.Listing(json: try JSON.parse("{}")) }
        }

        @Test func `the digest of the statements a check reads moves with those alone`() throws {
            func digest(_ reasons: Swift.String...) throws -> Swift.String? {
                try Self.held(try .init(json: try JSON.parse(#"{"repositories":[{"repository":"rule-codes/kit","known":true,"reasons":[\#(reasons.joined(separator: ","))]}]}"#)))
                    .digest(of: Fleet.Reason.Claim.traps)
            }
            let first = try digest(Self.trap)
            #expect(first != nil)
            #expect(try digest(Self.waiver, Self.trap) == first)
            #expect(try digest(Self.trap.replacing("bounded", with: "other")) != first)
            #expect(try digest(Self.waiver) == nil)
        }

        @Test func `an entry in either list counts once, in the order of the places`() throws {
            let (trap, waiver) = (try Fleet.Reason.list(parsing: "[\(Self.trap)]"), try Fleet.Reason.list(parsing: "[\(Self.waiver)]"))
            #expect(Fleet.Reason.joined([trap + waiver, trap]) == waiver + trap)
        }
    }
#endif
