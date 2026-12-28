#if Command && !os(Windows)
    import Fleet

    extension Fleet.Shell.Script {
        enum Language {
            case python
            case ruby
            case node
        }
    }

    extension Fleet.Shell.Script.Language {
        init?(tool: Swift.String) {
            if tool.hasPrefix("python") {
                self = .python
            } else if tool == "ruby" {
                self = .ruby
            } else if tool == "node" {
                self = .node
            } else {
                return nil
            }
        }

        var values: Swift.Set<Swift.String> {
            switch self {
            case .python: ["-W", "-X"]
            case .ruby: ["-I", "-r"]
            case .node: ["-r", "--require", "--import", "--input-type"]
            }
        }

        func isCode(_ option: Swift.String) -> Swift.Bool {
            guard option.hasPrefix("-") else { return false }
            if option.hasPrefix("--") { return self == .node && (option == "--eval" || option == "--print") }
            return self == .python ? option.last == "c" : option.last == "e" || (self == .node && option == "-p")
        }
    }
#endif
