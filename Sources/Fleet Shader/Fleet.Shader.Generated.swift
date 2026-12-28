#if Command
    package import Git
    internal import Fleet

    extension Fleet.Shader {
        package struct Generated: Sendable {
            package var path: Git.Path
            package var current: Swift.String
            package var wanted: Swift.String
        }
    }

    extension Fleet.Shader.Generated {

        package var fresh: Swift.Bool { current == wanted }
    }
#endif
