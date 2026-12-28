#if Command
    import Environment
    import File_System
    import Process
    import Fleet
    import Fleet_Source

    extension Fleet.Source.Application.Executable {
        static func running() throws(Fleet.Error) -> Self {
            .local(executable: "\(try Self.path())")
        }

        static func path() throws(Fleet.Error) -> File.Path {
            try path(of: CommandLine.arguments.first, in: Environment.read("PATH"))
        }

        static func path(of command: Swift.String?, in search: Swift.String?) throws(Fleet.Error) -> File.Path {
            guard let command, !command.isEmpty else {
                throw .configuration("the running rule executable has no command path")
            }
            if command.contains("/") { return try regular(command) }
            guard let search else {
                throw .configuration("PATH is not available, so the running executable cannot be found")
            }
            for folder in Process.Spawn.Executable.directories(in: search) {
                do { return try regular("\(folder.isEmpty ? "." : folder)/\(command)") } catch {}
            }
            throw .configuration("cannot resolve the running rule executable named \(command) through PATH")
        }

        private static func regular(_ text: Swift.String) throws(Fleet.Error) -> File.Path {
            let path = try Fleet.Application.Compose.path(text)
            let resolved: File.Path
            do throws(File.System.Canonical.Error) {
                resolved = try File.System.Canonical.resolve(path)
            } catch {
                throw .configuration("cannot resolve the rule executable \(path): \(error)")
            }
            guard File(resolved).stat.isFile else {
                throw .configuration("the rule executable is not a regular file: \(resolved)")
            }
            return resolved
        }
    }
#endif
