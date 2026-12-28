#if Command && !os(Windows)
    import File_System
    import Fleet

    extension Fleet.Shell {
        struct Script {
            let language: Language
            let text: Swift.String
            let arguments: [Swift.String]
            let folder: File.Directory
            let home: Swift.String
        }
    }

    extension Fleet.Shell.Script {
        init?(_ run: Fleet.Shell.Run, home: Swift.String) {
            guard let language = Language(tool: run.tool) else { return nil }
            var rest = run.arguments[...]
            var name = "-"
            var code: Swift.String?
            while code == nil, let option = rest.first, option.hasPrefix("-"), option != "-" {
                rest = rest.dropFirst()
                if language.isCode(option) {
                    guard let stated = rest.popFirst() else { return nil }
                    name = option
                    code = stated
                } else if language == .python, option == "-m" {
                    return nil
                } else if language.values.contains(option) {
                    rest = rest.dropFirst()
                }
            }
            if code == nil {
                name = rest.popFirst() ?? "-"
                code = name == "-" ? run.input : Fleet.Shell(home: home, following: .stated).script(name, in: run.folder)
            }
            guard let code else { return nil }
            let leading: [Swift.String] =
                switch language {
                case .python: [name]
                case .ruby: []
                case .node: language.isCode(name) ? ["node"] : ["node", name]
                }
            self.init(language: language, text: code, arguments: leading + rest, folder: run.folder, home: home)
        }

        func writes() -> Found {
            var lexer = Lexer(text, language: language)
            var evaluator = Evaluator(tokens: lexer.tokens(), script: self)
            return evaluator.found()
        }
    }
#endif
