#if Command
    import Fleet
    import Fleet_CI_Validation
    import Testing

    extension Fleet.CI.Validation.Readme.Family {
        @Suite
        struct Test {
            @Test func `the help gives each family on a line of its own`() {
                #expect(
                    Fleet.CI.Validation.Readme.Family.help == """
                        A: a README of its own shape, held only to the checks every README has. Choose it only when none of the other families fits.
                        C: the README of a repository that holds a process, not a package. Choose it for shared workflows, configuration or instructions, which nobody installs.
                        E: the README of a package. It holds, unstated, for every repository whose Package.swift offers a product, a fork included.
                        F: the README of a repository that holds nothing yet, or nothing any more. Choose it for a reserved name or a retired repository. Its README may be absent; one that is there holds a title and a status, one of: Archived, Namespace-reservation, Pre-implementation, Unnecessary.
                        G: the profile page of an organization. Choose it for a repository named .github, which holds profile/README.md.
                        vendored-upstream: an exemption: the README is an upstream's own text, and no check reads it. Choose it only for a copy of other people's code whose README stays as its author wrote it.
                        """
                )
            }
        }
    }
#endif
