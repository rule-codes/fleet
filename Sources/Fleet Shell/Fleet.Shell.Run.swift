#if Command && !os(Windows)
    package import File_System
    package import ISO_9945_Utility_Write
    internal import Fleet

    extension Fleet.Shell {
        package struct Run {
            package let folder: File.Directory
            package let command: ISO.`9945`.ShellCommandLanguage.Command.Simple
            package let input: Swift.String?
        }
    }

    extension Fleet.Shell.Run {
        package var words: [Swift.String] { command.words.map(\.text) }

        package var tool: Swift.String {
            guard let first = command.words.first, first.isLiteral else { return "" }
            return Fleet.Shell.name(of: first.text)
        }

        package var arguments: [Swift.String] { Swift.Array(words.dropFirst()) }
    }
#endif
