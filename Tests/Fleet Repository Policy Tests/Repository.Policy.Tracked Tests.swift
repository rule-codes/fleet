#if Command
    import Git
    import Fleet
    import Fleet_Repository_Policy
    import Testing

    enum `Fleet.Repository.Policy.Tracked Tests` {}

    extension `Fleet.Repository.Policy.Tracked Tests` {
        static let tracked: [Git.Path] = [
            ".github/FUNDING.yml",
            ".github/metadata.yaml",
            ".github/workflows/ci.yml",
            ".gitignore",
            ".spi.yml",
            "LICENSE-COMMERCIAL.md",
            "LICENSE.md",
            "Migrations.lock",
            "NOTICE.md",
            "Package.resolved",
            "Package.swift",
            "README.md",
            "Sources/Core/Core.swift",
            "Sources/Core/Migrations.lock",
            "Sources/Core Schema/Migrations.lock",
            "Tests/Core Tests/Migrations.lock",
            "Sources/Core Shims/include/core.h",
            "Sources/Core Shims/core.c",
            "Sources/Core Shims/module.modulemap",
            "Sources/Core/helper.c",
            "Sources/Core/Core.docc/Core.md",
            "Tests/Core Tests/__Snapshots__/Core Tests/value.1.txt",
            "Tests/Core Tests/Core Tests.swift",
            "Tests/Core Tests/Fixtures/input.json",
            "example/Package.swift",
            "example/README.md",
            "script.sh",
        ]

        static let found: [Git.Path] = [
            "Migrations.lock",
            "Package.resolved",
            "Sources/Core/Core.docc/Core.md",
            "Sources/Core/Migrations.lock",
            "Sources/Core/helper.c",
            "script.sh",
        ]

        @Suite
        struct Unit {
            @Test(arguments: ["atom", "standard", "composition", "extensions"])
            func `a library tracks only Swift, its README, licences, .gitignore, YAML and C in a Shims target`(
                class: Swift.String
            ) {
                #expect(Fleet.Repository.Policy.Tracked.findings(in: tracked, class: `class`) == found)
            }

            @Test(arguments: ["control", "product", "instance", "host", "fork", "none", ""])
            func `a repository that is not a library is not checked`(class: Swift.String) {
                #expect(Fleet.Repository.Policy.Tracked.findings(in: tracked, class: `class`).isEmpty)
            }

            @Test
            func `a finding is counted by its kind`() {
                #expect(
                    Fleet.Repository.Policy.Tracked.counts(of: found) == [
                        "*.lock": 2,
                        "*.resolved": 1,
                        "DocC catalog": 1,
                        "C outside a Shims target": 1,
                        "*.sh": 1,
                    ]
                )
            }

            @Test
            func `data under a fixtures or snapshots folder of the tests is admitted`() {
                let admitted: [Git.Path] = [
                    "Tests/Core Tests/Fixtures/LICENSE",
                    "Tests/Core Tests/__Snapshots__/Core Tests/value.1.txt",
                    "Tests/Core Tests/fixtures/input.json",
                    "Tests/Fixtures/Standard.json",
                    "Tests/Fuzz/Fixtures/Fuzz Value/plain",
                ]
                #expect(Fleet.Repository.Policy.Tracked.findings(in: admitted, class: "standard").isEmpty)
            }

            @Test
            func `code of another language and data outside those folders are not admitted`() {
                let refused: [Git.Path] = [
                    "Fixtures/input.json",
                    "Sources/Core/Fixtures/input.json",
                    "Tests/Core Tests/Fixtures",
                    "Tests/Core Tests/Fixtures/script.py",
                    "Tests/Core Tests/Fixtures/shim.c",
                    "Tests/Core Tests/input.json",
                    "Tests/Fixtures",
                ]
                #expect(Fleet.Repository.Policy.Tracked.findings(in: refused, class: "standard") == refused)
            }

            @Test
            func `C at the root of a Shims folder outside Sources is not admitted`() {
                let tracked: [Git.Path] = ["Core Shims/core.c", "Sources/Shims Core/core.h"]
                #expect(Fleet.Repository.Policy.Tracked.findings(in: tracked, class: "atom") == ["Core Shims/core.c", "Sources/Shims Core/core.h"])
            }

            @Test(arguments: [
                ("Tests/Core Tests/__Snapshots__/value.1.txt", "snapshot"), ("Notes.MD", "Notes.MD"), ("Makefile", "Makefile"), (".env", ".env"), ("a/b.JSON", "*.json"),
            ])
            func `a kind is the ending of the file, or its name where that says more`(path: Swift.String, kind: Swift.String) throws {
                let tracked = try Git.Path(path)
                #expect(Fleet.Repository.Policy.Tracked.kind(of: tracked) == kind)
                #expect(Fleet.Repository.Policy.Tracked.message(tracked, class: "atom").hasPrefix("`\(path)` (\(kind)) is a kind of file a library does not track; "))
            }
        }
    }
#endif
