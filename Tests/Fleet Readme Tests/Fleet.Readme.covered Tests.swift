#if Command
    import Fleet
    import Fleet_Laws
    import Fleet_Readme
    import Fleet_Test_Support
    import Testing

    @Suite(.instance)
    struct `Fleet.Readme.covered Tests` {
        static func line(_ texts: [Swift.String], kind: Swift.String = "standard") -> Swift.String? {
            let repository = Fleet.Repository.Slug(owner: "rule-codes", name: "ietf-rfc-3339")
            return Fleet.Readme.coverage(
                of: .init(repository: repository, kind: kind, description: "Use this package."),
                suites: Fleet.Readme.Suite.found(in: texts)
            )
        }

        @Test
        func `a standard that no public suite covers says that only its own tests do`() {
            #expect(
                Self.line(["/IETF RFC 3339 Tests/Date Tests.swift"])
                    == "Only this package's own tests cover it: no public test program and no public test data does."
            )
            #expect(Self.line([], kind: "composition") == nil)
        }

        @Test
        func `a test program and test data are named, from the names of files and from a workflow`() {
            #expect(
                Self.line(["/HTTP Tests/h2spec Tests.swift", "run: ./autobahn/run.sh"], kind: "composition")
                    == "Besides its own tests, this package is covered by the public test programs Autobahn Testsuite and h2spec."
            )
            #expect(
                Self.line(["/Tests/Wycheproof.X25519.swift", "/Tests/toml-test/valid/a.toml"])
                    == "Besides its own tests, this package is covered by the public test data of toml-test and Wycheproof."
            )
            #expect(
                Self.line(["/Autobahn/Echo.swift", "/hpack-test-case/story_00.json"])
                    == "Besides its own tests, this package is covered by the public test program Autobahn Testsuite, "
                    + "and by the public test data of hpack-test-case."
            )
        }

        @Test
        func `a longer word that holds the name of a suite is no suite`() {
            #expect(Fleet.Readme.Suite.found(in: ["/TOML Test Support/Acvpx.swift", "/bogota.swift"]).isEmpty)
        }

        @Test
        func `the line is written by the generator and is no person's text`() {
            let repository = Fleet.Repository.Slug(owner: "rule-codes", name: "ietf-rfc-3339")
            let readme = Fleet.Readme.render(
                repository: repository,
                row: .init(repository: repository, kind: "standard", description: "Use this package."),
                manifest: .init(products: [.init(name: "IETF RFC 3339", kind: "library")]),
                interface: nil,
                laws: .init(),
                suites: Fleet.Readme.Suite.found(in: ["/Tests/Wycheproof.swift"])
            )
            #expect(readme.contains("Besides its own tests, this package is covered by the public test data of Wycheproof."))
            #expect(Fleet.Readme.handwritten(in: readme).isEmpty)
        }
    }
#endif
