#if Command
    import Environment
    import File_System
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Sweep {
        static func output(_ lines: [Swift.String]) throws(Fleet::Fleet.Error) {
            let text = lines.map { $0 + "\n" }.joined()
            guard let file = Environment.read("GITHUB_OUTPUT"), !file.isEmpty else {
                print(text, terminator: "")
                return
            }
            let path = try Fleet.Application.Compose.path(file)
            let earlier = File.System.Stat.exists(at: path) ? try Fleet::Fleet.Composition.text(at: path) : ""
            try Fleet.Application.Compose.write(earlier + text, at: file)
            print(text, terminator: "")
        }
    }
#endif
