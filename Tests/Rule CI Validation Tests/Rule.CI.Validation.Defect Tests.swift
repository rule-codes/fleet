#if Command
    import Rule
    import Rule_CI_Validation
    import Testing

    extension Rule.CI.Validation.Defect {
        @Suite
        struct Test {
            @Test func `each defect names its place`() {
                #expect(
                    Rule.CI.Validation.Defect.unreadableSubject(root: "/a", reason: "gone").message
                        == "subject root is not a readable directory: /a (gone)"
                )
                #expect(Rule.CI.Validation.Defect.unreadableFile(path: "/a/b").message == "file could not be read: /a/b")
            }
        }
    }
#endif
