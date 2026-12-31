#if Command
    import Fleet
    import Testing

    @testable import Fleet_Compare

    @Suite struct `Fleet.Compare.Requirements Tests` {
        static func requires(_ sources: [Swift.String], _ member: Swift.String) throws -> Swift.Bool {
            var requirements = Fleet.Compare.Requirements()
            for source in sources { requirements.read(source) }
            let declaration = try #require(Fleet.Compare.Source(member).declarations.first)
            return requirements.require(declaration)
        }

        @Test(arguments: ["struct", "class", "enum", "actor"])
        func `a type of each kind requires the members its protocol asks for`(kind: Swift.String) throws {
            let sources = ["protocol P { func f() }", "\(kind) A: P {}"]
            #expect(try Self.requires(sources, "extension A { func f() {} }"))
            #expect(try !Self.requires(sources, "extension A { func g() {} }"))
        }

        @Test func `a conformance written on an extension counts, one without a clause or a name does not`() throws {
            #expect(try Self.requires(["protocol P { func f() }", "struct A {}", "extension A: P {}"], "extension A { func f() {} }"))
            #expect(try !Self.requires(["protocol P { func f() }", "struct A {}"], "extension A { func f() {} }"))
            #expect(try !Self.requires(["protocol P { func f() }", "extension <B>: P {}"], "extension A { func f() {} }"))
        }

        @Test(arguments: [("init()", "init() {}"), ("var id: Int { get }", "var id: Int { 0 }")])
        func `an initializer and a property of a protocol are asked for`(requirement: Swift.String, member: Swift.String) throws {
            #expect(try Self.requires(["protocol P { \(requirement) }", "struct A: P {}"], "extension A { \(member) }"))
        }

        @Test func `a member of a protocol that is no function, initializer or property asks for nothing`() throws {
            #expect(try !Self.requires(["protocol P { associatedtype f }", "struct A: P {}"], "extension A { func f() {} }"))
        }

        @Test func `what two sources say of one name is taken together`() throws {
            let sources = ["protocol P { func f() }\nstruct A: P {}", "protocol P { func g() }\nprotocol Q { func h() }\nextension A: Q {}"]
            for member in ["f", "g", "h"] {
                #expect(try Self.requires(sources, "extension A { func \(member)() {} }"))
            }
        }

        @Test func `a refined protocol is followed once, and a type without a conformance requires nothing`() throws {
            let sources = ["protocol D { func d() }", "protocol B: D {}", "protocol C: D {}", "protocol E: B, E {}", "struct A: B, C, E {}"]
            #expect(try Self.requires(sources, "extension A { func d() {} }"))
            #expect(try !Self.requires(sources, "extension A { func other() {} }"))
            #expect(try !Self.requires(sources, "extension Unknown { func d() {} }"))
            #expect(try !Self.requires(sources, "func d() {}"))
        }
    }
#endif
