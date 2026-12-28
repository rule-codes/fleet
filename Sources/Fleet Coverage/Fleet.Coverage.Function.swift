#if Command
    package import Git
    package import Fleet

    extension Fleet.Coverage {
        package struct Function: Sendable, Hashable {
            package let target: Swift.String
            package let mangled: Swift.String
            package var name: Swift.String
            package let file: Git::Git.Path
            package let line: Swift.Int
            package let column: Swift.Int
            package let count: Swift.Int
            package var exception: Fleet.Coverage.Exception?

            package init(
                target: Swift.String,
                mangled: Swift.String,
                name: Swift.String? = nil,
                file: Git::Git.Path,
                line: Swift.Int,
                column: Swift.Int = 1,
                count: Swift.Int
            ) {
                self.target = target
                self.mangled = mangled
                self.name = name ?? mangled
                self.file = file
                self.line = line
                self.column = column
                self.count = count
            }
        }
    }

    extension Fleet.Coverage.Function {
        package static func generated(_ file: Git::Git.Path) -> Swift.Bool {
            file.components.dropLast().contains("Generated")
        }

        package var generated: Swift.Bool { Self.generated(file) }
    }
#endif
