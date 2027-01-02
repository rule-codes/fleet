#if Command
    import Fleet
    import Fleet_Test_Support
    import Testing

    @Suite(.instance) struct `Fleet.Inventory.computed Tests` {
        private static let placement: Swift.String = """
            {"owners": ["rule-codes"], "placement": [
              {"repository": "rule-codes/Docker", "class": "atom"},
              {"repository": "rule-codes/byte", "class": "composition"},
              {"repository": "rule-codes/unstated"},
              {"repository": "rule-codes/letter", "class": "composition"},
              {"repository": "rule-codes/ietf-rfc-3986", "class": "standard"},
              {"repository": "rule-codes/standard-library-extensions", "class": "extensions"},
              {"repository": "rule-works/shop", "class": "product"}
            ]}
            """

        private static let catalogue: Swift.String = """
            {"entries": [
              {"repository": "rule-codes/docker", "class": "atom", "computed": "composition"},
              {"repository": "rule-codes/byte", "class": "composition", "computed": "atom", "takes": ["rule-codes/Bit"], "gated": ["rule-codes/collection"]},
              {"repository": "rule-codes/unstated", "computed": "atom"},
              {"repository": "rule-codes/letter", "class": "composition"},
              {"repository": "rule-codes/ietf-rfc-3986", "class": "standard", "computed": "composition"},
              {"repository": "rule-codes/standard-library-extensions", "class": "extensions", "computed": "atom"},
              {"repository": "rule-works/shop", "computed": "atom"}
            ]}
            """

        private func classed() throws -> Fleet.Inventory {
            let text = try Fleet.Inventory.computed(
                Swift.Array(Self.placement.utf8),
                by: Swift.Array(Self.catalogue.utf8)
            )
            return try .init(Swift.Array(text.utf8))
        }

        @Test func `a library has the class census computed, whatever is stated`() throws {
            let inventory = try classed()
            #expect(inventory["rule-codes/docker"]?.kind == "composition")
            #expect(inventory["rule-codes/byte"]?.kind == "atom")
            #expect(inventory["rule-codes/unstated"]?.kind == "atom")
        }

        @Test func `a library census computed no class for has none`() throws {
            let letter = try classed()["rule-codes/letter"]
            let row = try #require(letter)
            #expect(row.kind == nil)
        }

        @Test func `a library takes what census lists for it, behind a trait or not`() throws {
            let inventory = try classed()
            #expect(inventory["rule-codes/byte"]?.takes == ["rule-codes/bit", "rule-codes/collection"])
            #expect(inventory["rule-codes/docker"]?.takes == [])
        }

        @Test func `a standard, an extensions package and a product keep their stated class`() throws {
            let inventory = try classed()
            #expect(inventory["rule-codes/ietf-rfc-3986"]?.kind == "standard")
            #expect(inventory["rule-codes/standard-library-extensions"]?.kind == "extensions")
            #expect(inventory["rule-works/shop"]?.kind == "product")
        }

        @Test func `a placement that is none, or no JSON, is refused`() {
            for placement in ["{}", "none"] {
                #expect(throws: Fleet.Error.self, "\(placement)") {
                    try Fleet.Inventory.computed(Swift.Array(placement.utf8), by: Swift.Array(Self.catalogue.utf8))
                }
            }
        }

        @Test func `a catalogue with no entries is refused, not read as no class`() {
            #expect(throws: Fleet.Error.self) {
                try Fleet.Inventory.computed(Swift.Array(Self.placement.utf8), by: Swift.Array("{}".utf8))
            }
        }
    }
#endif
