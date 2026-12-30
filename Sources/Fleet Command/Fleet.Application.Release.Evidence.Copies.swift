#if Command
    import Fleet

    extension Fleet.Application.Release.Evidence {
        enum Copies {}
    }

    extension Fleet.Application.Release.Evidence.Copies {
        static let window = 6

        static let extensions = [".swift", ".c", ".h", ".cpp", ".m", ".mm"]

        static func lines(of text: Swift.String) -> [Line] {
            var found: [Line] = []
            for (number, raw) in zip(1..., text.split(separator: "\n", omittingEmptySubsequences: false)) {
                let line = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                guard line.contains(where: { $0.isLetter || $0.isNumber }) else { continue }
                if ["//", "/*", "*", "import ", "@_exported", "#if", "#else", "#elseif", "#endif", "#include", "#import"].contains(where: line.hasPrefix) { continue }
                found.append(.init(number: number, text: line))
            }
            return found
        }
    }
#endif
