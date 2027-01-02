#if Command
    import Git
    import Fleet
    import Fleet_Test_Support
    import Testing

    extension Fleet.Repository.Slug {
        @Suite(.instance) struct Test {
            @Test func `owner/name reads as a slug and writes back the same`() {
                let slug = Fleet.Repository.Slug("rule-codes/example")
                #expect(slug == Fleet.Repository.Slug(owner: "rule-codes", name: "example"))
                #expect(slug?.description == "rule-codes/example")
            }

            @Test(arguments: ["", "example", "rule-codes/", "/example", "rule-codes/example/more"])
            func `a text that is not owner/name is no slug`(text: Swift.String) {
                #expect(Fleet.Repository.Slug(text) == nil)
            }

            @Test(arguments: [("groue/GRDB.swift", "rule-forks/groue-GRDB.swift"), ("apple/swift-log", "rule-forks/apple-swift-log")])
            func `a fork is named for its source's owner and name, as the source spells both`(source: Swift.String, fork: Swift.String) {
                #expect(Fleet.Repository.Slug(source)?.fork(in: "rule-forks") == Fleet.Repository.Slug(fork))
            }

            @Test(
                arguments: [
                    ("apple/swift-nio", "Apache-2.0", "rule-forks/swift-nio"), ("Apple/swift-nio", nil, "rule-forks/swift-nio"),
                    ("groue/GRDB.swift", "MIT", "rule-forks/groue-GRDB.swift"), ("groue/GRDB.swift", nil, "rule-forks/groue-GRDB.swift"),
                    ("weichsel/Zip", "BSD-3-Clause", "rule-forks/Zip"), ("weichsel/Zip", "BSD-2-Clause", "rule-forks/weichsel-Zip"),
                ] as [(Swift.String, Swift.String?, Swift.String)]
            )
            func `a new fork of Apple's or of BSD-3 code is named without the owner`(source: Swift.String, licence: Swift.String?, fork: Swift.String) throws {
                let source = try #require(Fleet.Repository.Slug(source))
                #expect(source.fork(licensed: licence, in: "rule-forks").description == fork)
                #expect(source.forks(in: "rule-forks").contains(source.fork(licensed: licence, in: "rule-forks")))
            }

            @Test(arguments: [
                ("https://github.com/rule-codes/geometry", "rule-codes/geometry"),
                ("https://github.com/rule-codes/geometry.git", "rule-codes/geometry"),
                ("https://github.com/rule-codes/geometry/", "rule-codes/geometry"),
                ("git@github.com:rule-codes/geometry.git", "rule-codes/geometry"),
                ("ssh://git@github.com/rule-codes/geometry.git", "rule-codes/geometry"),
                ("http://local_proxy@127.0.0.1:40783/git/rule-codes/geometry", "rule-codes/geometry"),
                ("/srv/mirrors/rule-codes/geometry", "rule-codes/geometry"),
            ])
            func `the repository is the last two segments of origin's URL`(remote: Swift.String, expected: Swift.String) {
                #expect(Fleet.Repository.Slug(remote: remote)?.description == expected)
            }

            @Test(arguments: [("langsmith-api", "langsmith"), ("pagerduty-api", "pagerduty"), ("docusign-api", "docusign")])
            func `a vendor of one word before api is titled by that word`(name: Swift.String, title: Swift.String) {
                #expect(Fleet.Repository.Slug(owner: "acme", name: name).title(in: "acme") == title)
            }

            @Test(arguments: ["", "swift-geometry", "https://github.com/swift-geometry", "https://github.com", "git@github.com:"])
            func `a URL that names no owner and name gives no repository`(remote: Swift.String) {
                #expect(Fleet.Repository.Slug(remote: remote) == nil)
            }
        }
    }
#endif
