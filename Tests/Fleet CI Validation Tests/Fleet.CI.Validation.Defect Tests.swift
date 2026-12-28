#if Command
    import Fleet
    import Fleet_CI_Validation
    import Testing

    extension Fleet.CI.Validation.Defect {
        @Suite
        struct Test {
            @Test func `each defect names its place`() {
                #expect(
                    Fleet.CI.Validation.Defect.unreadableSubject(root: "/a", reason: "gone").message
                        == "subject root is not a readable directory: /a (gone)"
                )
                #expect(Fleet.CI.Validation.Defect.unreadableFile(path: "/a/b").message == "file could not be read: /a/b")
            }
        }
    }
#endif
