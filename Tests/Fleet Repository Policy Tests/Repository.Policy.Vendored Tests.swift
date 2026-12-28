#if Command
    import Git
    import Fleet
    import Fleet_Repository_Policy
    import Testing

    extension Fleet.Repository.Policy.Vendored {
        @Suite
        struct Test {
            @Test(arguments: [
                "Tests/Core Tests/Fixtures/web-platform-tests/urltestdata.json",
                "Tests/Core Tests/Fixtures/suite/COMMIT",
                "Tests/Core Tests/Fixtures/fonts/serif.ttf",
                "Sources/Core Shims/vendor/zlib/zlib.c",
            ])
            func `a folder of files from others without a licence file is a finding`(path: Swift.String) throws {
                let findings = Fleet.Repository.Policy.Vendored.findings(in: [try Git.Path(path)])
                #expect(findings.map(\.code) == ["NOTICE-002"])
                #expect(findings.map(\.refuses) == [false])
            }

            @Test(arguments: [
                ["Tests/Fixtures/testsuite/align.wast", "Tests/Fixtures/testsuite/LICENSE"],
                ["Tests/Fixtures/web-platform-tests/a.json", "Tests/Fixtures/web-platform-tests/LICENSE.md"],
                ["Tests/Fixtures/ACVP/a.rsp", "Tests/Fixtures/ACVP LICENSE"],
                ["Tests/Core Tests/Fixtures/input.json", "Sources/Core/Core.swift"],
            ])
            func `a folder with its licence file, and our own fixtures, hold`(paths: [Swift.String]) throws {
                let tracked = try paths.map { try Git.Path($0) }
                #expect(Fleet.Repository.Policy.Vendored.findings(in: tracked).isEmpty)
            }
        }
    }
#endif
