#if Command
    internal import Product_Macro
    internal import Rule

    extension Rule.Limits {
        @Memberwise
        package struct Part: Hashable, Sendable {
            package let index: Swift.Int
            package let count: Swift.Int
        }
    }

    extension Rule.Limits.Part {
        package init?(_ text: Swift.String) {
            let words = text.split(separator: "/", omittingEmptySubsequences: false)
            guard words.count == 2, let index = Swift.Int(words[0]), let count = Swift.Int(words[1]), (1...10).contains(count), (1...count).contains(index)
            else { return nil }
            self.init(index: index, count: count)
        }

        package var arguments: [Swift.String] {
            guard count > 1 else { return [] }
            guard index == 1 else { return ["--filter", Self.pattern(index, of: count)] }
            return (2...count).flatMap { ["--skip", Self.pattern($0, of: count)] }
        }

        package static func pattern(_ index: Swift.Int, of count: Swift.Int) -> Swift.String {
            let digits = stride(from: index - 1, to: 10, by: count).map(Swift.String.init).joined()
            return ":[0-9]*[\(digits)]:[0-9]+$"
        }
    }
#endif
