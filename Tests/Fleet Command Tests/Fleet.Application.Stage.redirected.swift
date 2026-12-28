#if Command && !os(Windows)
    import Fleet

    @testable import Fleet_Command

    extension Fleet.Application.Stage {
        var redirected: [Swift.String: Swift.String] {
            [
                "GIT_CONFIG_COUNT": "2", "GIT_CONFIG_KEY_0": "url.\(root)/origin/.insteadOf", "GIT_CONFIG_VALUE_0": "https://github.com/",
                "GIT_CONFIG_KEY_1": "core.hooksPath", "GIT_CONFIG_VALUE_1": "/dev/null",
            ]
        }
    }
#endif
