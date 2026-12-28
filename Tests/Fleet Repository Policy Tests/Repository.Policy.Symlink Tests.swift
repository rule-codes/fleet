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
        }
    }
#endif
