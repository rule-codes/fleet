#if Command
    internal import Rule

    extension Rule.Break {
        package enum Switch {}
    }

    extension Rule.Break.Switch {
        package static let variable = "RULE_BREAK"

        package static let file = "Rule Break Switch.swift"

        static let function = "__ruleBreak"

        package static let source = """
            @_silgen_name("getenv")
            nonisolated private func __ruleBreakVariable(_ name: Swift.UnsafePointer<Swift.CChar>) -> Swift.UnsafePointer<Swift.CChar>?

            nonisolated private let __ruleBreakNumber: Swift.Int = {
                guard let text = __ruleBreakVariable("\(variable)") else { return -1 }
                return Swift.Int(Swift.String(cString: text)) ?? -1
            }()

            @usableFromInline nonisolated func __ruleBreak(_ number: Swift.Int) -> Swift.Bool { number == __ruleBreakNumber }

            @usableFromInline nonisolated func __ruleBreak(_ number: Swift.Int, _ value: Swift.Bool) -> Swift.Bool {
                number == __ruleBreakNumber ? !value : value
            }

            """

        package static func manifest(_ text: Swift.String) -> Swift.String {
            let parts = text.split(separator: ".treatAllWarnings(as: .error)", omittingEmptySubsequences: false)
            return (parts.prefix(1) + parts.dropFirst().map { $0.first == "," ? $0.dropFirst() : $0 }).joined()
        }
    }
#endif
