#if Command
    internal import Fleet

    extension Fleet.Composition.Log {
        package static func ended(exit code: some Swift.BinaryInteger, _ text: Swift.String) -> Swift.Bool {
            if passed(exit: code, text) { return true }
            guard code == 1, unread(in: text) != nil, !failed(in: text) else { return false }
            let crashes = ["unexpected signal", "exited with signal", "Fatal error", "error: posix_spawn error"]
            return !plain(text).split(separator: "\n").contains { line in crashes.contains { line.contains($0) } }
        }
    }
#endif
