#if Command
    internal import Fleet

    extension Fleet.Limits {
        package struct Part: Hashable, Sendable {
            package let index: Swift.Int
            package let count: Swift.Int

            package init?(index: Swift.Int, count: Swift.Int) {
                guard (1...10).contains(count), (1...count).contains(index) else { return nil }
                self.index = index
                self.count = count
            }
        }
    }

    extension Fleet.Limits.Part {
        package init?(_ text: Swift.String) {
            let words = text.split(separator: "/", omittingEmptySubsequences: false)
            guard words.count == 2, let index = Swift.Int(words[0]), let count = Swift.Int(words[1]) else { return nil }
            self.init(index: index, count: count)
        }

        package var arguments: [Swift.String] {
            guard count > 1 else { return [] }
            guard index == 1 else { return ["--filter", pattern(index)] }
            return (2...count).flatMap { ["--skip", pattern($0)] }
        }

        private func pattern(_ index: Swift.Int) -> Swift.String {
            let digits = (0..<10).filter { $0 % count == index - 1 }.map(Swift.String.init).joined()
            return ":[0-9]*[\(digits)]:[0-9]+$"
        }
    }
#endif
