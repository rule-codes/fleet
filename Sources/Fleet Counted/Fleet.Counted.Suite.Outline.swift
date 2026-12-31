#if Command
    internal import Source
    internal import Source_Swift
    internal import Fleet
    import SwiftParser
    import SwiftSyntax

    extension Fleet.Counted.Suite {
        package enum Outline {}
    }

    extension Fleet.Counted.Suite.Outline {
        package static var text: Swift.String {
            let empty = Source::Source.Swift.Plan(values: [], calls: [], refusals: [])
            return text(of: Fleet.Counted.Suite(module: "Swift", imports: [], plan: empty).text)
        }

        package static let benchmark = """
            public enum Benchmark {
                public static func consume<Value: ~Copyable>(_ value: borrowing Value) {}
            }

            """

        static func text(of suite: Swift.String) -> Swift.String {
            let visitor = Visitor(viewMode: .all)
            visitor.walk(Parser.parse(source: suite))
            return (["struct \(Fleet.Counted.Suite.name) {"] + visitor.members.map { "    \($0)" } + ["}", ""]).joined(separator: "\n")
        }

        package static func arguments(of settings: [Swift.String]) -> [Swift.String] {
            settings.flatMap { setting -> [Swift.String] in
                let parts = setting.split(separator: "\"")
                let value = parts.count > 1 ? Swift.String(parts[1]) : ""
                return switch setting.prefix(while: { $0 != "(" }) {
                case ".enableUpcomingFeature": ["-enable-upcoming-feature", value]
                case ".enableExperimentalFeature": ["-enable-experimental-feature", value]
                case ".define": ["-D\(value)"]
                case ".defaultIsolation": setting.contains("MainActor") ? ["-default-isolation", "MainActor"] : []
                case ".strictMemorySafety": ["-strict-memory-safety"]
                default: []
                }
            }
        }
    }
#endif
