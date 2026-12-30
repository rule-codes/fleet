#if Command
    internal import Fleet

    extension Fleet.Composition.Log {
        package static func completed(_ text: Swift.String) -> Swift.Bool {
            let lines = plain(text).split(separator: "\n")
            let suites = lines.filter { $0.hasPrefix("Test Suite 'All tests' ") || $0.hasPrefix("Test Suite 'Selected tests' ") }
            let ended = (
                testing: lines.count { $0.contains("Test run with ") },
                classic: suites.count { $0.contains(" passed at ") || $0.contains(" failed at ") }
            )
            guard lines.count(where: { $0.contains("Test run started.") }) <= ended.testing,
                suites.count(where: { $0.contains(" started at ") }) <= ended.classic
            else { return false }
            return ended.testing > 0 || ended.classic > 0
        }
    }
#endif
