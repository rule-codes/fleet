#if Command
    package import Fleet

    extension Fleet.Fork.Eval {
        package struct Suite: Swift.Sendable, Swift.Hashable {
            package var name: Swift.String
            package var library: Library
            package var runner: Swift.String

            package init(name: Swift.String, library: Library, runner: Swift.String) {
                self.name = name
                self.library = library
                self.runner = runner
            }
        }
    }

    extension Fleet.Fork.Eval.Suite {
        package var floor: Swift.String { "\(runner) \(library.rawValue)" }

        package var pattern: Swift.String {
            if !name.contains(".") { return "^\(name)\\.[^/]+\\(" }
            let escaped = name.map { $0.isLetter || $0.isNumber || $0 == "_" ? Swift.String($0) : "\\\($0)" }.joined()
            return "^\(escaped)/"
        }

        package static func labels(_ suites: [Self]) -> [Self: Swift.String] {
            let repeated = Swift.Dictionary(grouping: suites, by: \.name).filter { $0.value.count > 1 }
            return Swift.Dictionary(
                suites.map { ($0, repeated[$0.name] == nil ? $0.name : "\($0.name) in \($0.runner)") },
                uniquingKeysWith: { first, _ in first }
            )
        }

        package static func all(listed output: Swift.String, runner: Swift.String) -> [Self] {
            var seen: Swift.Set<Self> = []
            return output.split(separator: "\n").compactMap { line -> Self? in
                guard let dot = line.firstIndex(of: "."), dot != line.startIndex else { return nil }
                guard line.hasPrefix("(extension in ") || !line[..<dot].contains(" ") else { return nil }
                let library: Library = line.hasSuffix(")") ? .testing : .xctest
                let isNested = line.contains("/")
                if library == .xctest, !isNested || line.contains(" ") { return nil }
                let suite = Self(name: Swift.String(line.prefix { $0 != (isNested ? "/" : ".") }), library: library, runner: runner)
                return seen.insert(suite).inserted ? suite : nil
            }
        }
    }
#endif
