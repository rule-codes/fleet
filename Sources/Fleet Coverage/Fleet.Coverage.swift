#if Command
    package import Fleet
    package import Path

    extension Fleet {
        package enum Coverage {}
    }

    extension Fleet.Coverage {
        package static func isGenerated(_ file: Path::Path) -> Swift.Bool {
            Path::Path.Components(file).dropLast().contains("Generated")
        }
    }
#endif
