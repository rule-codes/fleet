#if Command
    import Fleet

    extension Fleet.Application.Secrets.Run {
        static func command(log: Swift.String) -> [Swift.String] {
            [
                "valgrind", "--error-limit=no", "--track-origins=yes", "--leak-check=no", "--num-callers=60", "--demangle=no", "--xml=yes", "--xml-file=\(log)",
            ]
        }

        static func failure(_ said: Swift.String) -> Swift.String {
            let isCrash = ["VALGRIND INTERNAL ERROR", "valgrind: the 'impossible' happened"].contains { said.contains($0) }
            return isCrash ? "valgrind itself crashed, so nothing is known of the tests" : "the tests did not pass under valgrind"
        }
    }
#endif
