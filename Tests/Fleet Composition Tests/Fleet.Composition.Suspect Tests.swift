#if Command
    import Fleet
    import Package_Manager_Model
    import Testing

    @testable import Fleet_Composition

    @Suite struct `Fleet.Composition.Suspect Tests` {
        static func suspects(_ line: Swift.String) throws -> [Swift.String] {
            let optics = `Fleet.Composition Tests`.optics(extra: [
                .init(name: "Client", kind: .regular, dependencies: [.product(name: "Prism Kit", package: "prisms"), .byName("Beam-product")])
            ])
            let found = try Fleet.Composition([optics, `Fleet.Composition Tests`.prisms()]).suspects(in: "Building\n\(line)\n")
            #expect(found.allSatisfy { $0.line == line })
            return found.map { "\($0.member.name)" }
        }

        @Test func `an error that begins with a member's name suspects it, in any capitals`() throws {
            #expect(try Self.suspects("error: 'Prisms': the manifest does not compile") == ["prisms"])
            #expect(try Self.suspects("error: 'other': the manifest does not compile").isEmpty)
            #expect(try Self.suspects("error: 'prisms' has no colon").isEmpty)
            #expect(try Self.suspects("error: '': no name").isEmpty)
            #expect(try Self.suspects("an error: 'prisms': not at the start").isEmpty)
        }

        @Test func `a product that needs a later platform suspects each member that takes it`() throws {
            func raised(_ product: Swift.String) -> Swift.String {
                "error: The package product '\(product)' requires minimum platform version 27.0 for the macOS platform"
            }
            #expect(try Self.suspects(raised("Prism Kit")) == ["optics"])
            #expect(try Self.suspects(raised("Prism Kit-product")) == ["optics"])
            #expect(try Self.suspects(raised("Beam-product-product")) == ["optics"])
            #expect(try Self.suspects(raised("Lens Macro")) == ["optics"])
            #expect(try Self.suspects(raised("Lens")).isEmpty)
            #expect(try Self.suspects(raised("")).isEmpty)
            #expect(try Self.suspects("error: The package product 'Prism Kit' is not found").isEmpty)
        }
    }
#endif
