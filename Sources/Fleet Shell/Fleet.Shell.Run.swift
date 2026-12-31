#if Command && !os(Windows)
    public import File_System
    public import ISO_9945_Utility_Write
    public import Fleet

    extension Fleet.Shell {
        public struct Run {
            public let folder: File.Directory
            public let command: ISO.`9945`.ShellCommandLanguage.Command.Simple
            public let input: Swift.String?
        }
    }

    extension Fleet.Shell.Run {
        public var words: [Swift.String] { command.words.map(\.text) }

        public var tool: Swift.String {
            guard let first = command.words.first, first.isLiteral else { return "" }
            return Fleet.Shell.name(of: .init(first.text)).text
        }

        public var arguments: [Swift.String] { Swift.Array(words.dropFirst()) }
    }

    extension Fleet.Shell.Run: Swift.Sendable {}
    extension Fleet.Shell.Run: Swift.Equatable {}
    extension Fleet.Shell.Run: Swift.Hashable {}
#endif
