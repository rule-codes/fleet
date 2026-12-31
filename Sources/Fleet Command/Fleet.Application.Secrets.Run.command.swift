#if Command
    import Fleet

    extension Fleet.Application.Secrets.Run {
        static func command(log: Swift.String) -> [Swift.String] {
            [
                "valgrind", "--error-limit=no", "--track-origins=yes", "--leak-check=no", "--num-callers=60", "--demangle=no", "--xml=yes", "--xml-file=\(log)",
            ]
        }
    }
#endif
