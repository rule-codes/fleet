#if Command && !os(Windows)
    import Rule

    @testable import Rule_Command

    extension Rule.Application.Stage {
        var redirected: [Swift.String: Swift.String] {
            [
                "GIT_CONFIG_COUNT": "2", "GIT_CONFIG_KEY_0": "url.\(root)/origin/.insteadOf", "GIT_CONFIG_VALUE_0": "https://github.com/",
                "GIT_CONFIG_KEY_1": "core.hooksPath", "GIT_CONFIG_VALUE_1": "/dev/null",
            ]
        }
    }
#endif
