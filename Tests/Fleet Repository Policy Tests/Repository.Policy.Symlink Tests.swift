#if Command
    import Git
    import Fleet
    import Fleet_Repository_Policy
    import Testing

    extension Fleet.Repository.Policy.Symlink {
        @Suite
        struct Test {
            @Test
            func `only missing targets are findings`() throws {
                let root = Fixture()
                try root.createDirectory()
                defer { root.remove() }

                #expect(root.createEmptyTarget())
                try root.linkLiveToTarget()
                try root.linkBrokenToMissing()

                let findings = try Fleet.Repository.Policy.Symlink.findings(at: root.path)

                #expect(findings.map { "\($0.path)" } == ["broken"])
            }

            @Test
            func `a missing target is found in a folder below the root, in the order of the paths`() throws {
                let root = Fixture()
                try root.createDirectory()
                defer { root.remove() }
                try root.createFolder("b/c")
                try root.createFolder("a")
                try root.linkBroken(at: "b/c/broken")
                try root.linkBroken(at: "a/broken")

                let findings = try Fleet.Repository.Policy.Symlink.findings(at: root.path)

                #expect(findings.map { "\($0.path)" } == ["a/broken", "b/c/broken"])
            }

            @Test(arguments: ["", "/no/such/folder"])
            func `a root that is no folder is refused`(root: Swift.String) {
                #expect(throws: Fleet.Repository.Policy.Symlink.Error.unreadableRoot(root)) {
                    try Fleet.Repository.Policy.Symlink.findings(at: root)
                }
            }

            @Test
            func `a name with a control character is refused with its path`() throws {
                let root = Fixture()
                try root.createDirectory()
                defer { root.remove() }
                try root.createFolder("a\u{1}b")
                #expect(throws: Fleet.Repository.Policy.Symlink.Error.unreadablePath("a\u{1}b")) {
                    try Fleet.Repository.Policy.Symlink.findings(at: root.path)
                }
            }
        }
    }
#endif
