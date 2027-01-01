#if Command
    package import Byte
    package import Git
    internal import Fleet

    extension Fleet.Source.Repaired {
        package struct Repair: Sendable, Equatable {
            package let rule: Swift.String
            package let file: Git.Path
            package let lines: [Swift.Int]

            package init(rule: Swift.String, file: Git.Path, lines: [Swift.Int]) {
                self.rule = rule
                self.file = file
                self.lines = lines.sorted()
            }
        }
    }

    extension Fleet.Source.Repaired.Repair {
        package static func lines(before: [Byte]?, after: [Byte]?) -> [Swift.Int] {
            guard let before else { return [] }
            let lines = Self.split(before)
            guard let after else { return zip(lines, 1...).map(\.1) }
            var texts: [Swift.ArraySlice<Byte>: Swift.Int] = [:]
            let old = Swift.Array(zip(Self.numbers(of: lines, in: &texts), 1...))
            let new = Self.numbers(of: Self.split(after), in: &texts)
            let head = zip(old, new).prefix { $0.0 == $1 }.count
            let tail = zip(old.dropFirst(head).reversed(), new.dropFirst(head).reversed()).prefix { $0.0 == $1 }.count
            return Self.touched(old.dropFirst(head).dropLast(tail), from: new.dropFirst(head).dropLast(tail))
        }

        private static func numbers(
            of lines: [Swift.ArraySlice<Byte>],
            in texts: inout [Swift.ArraySlice<Byte>: Swift.Int]
        ) -> [Swift.Int] {
            lines.map { line in
                let number = texts[line] ?? texts.count
                texts[line] = number
                return number
            }
        }

        private static func touched(_ old: Swift.ArraySlice<(Swift.Int, Swift.Int)>, from new: Swift.ArraySlice<Swift.Int>) -> [Swift.Int] {
            var lower = [0] + new.map { _ in 0 }
            var rows = [lower]
            for (line, _) in old.reversed() {
                var row = [0]
                row.reserveCapacity(lower.count)
                var right = 0
                for (other, (down, diagonal)) in zip(new.reversed(), zip(lower.dropFirst(), lower)) {
                    right = line == other ? diagonal &+ 1 : max(down, right)
                    row.append(right)
                }
                rows.append(row)
                lower = row
            }
            rows.reverse()
            var touched: [Swift.Int] = []
            var passed = 0
            for ((line, number), (upper, lower)) in zip(old, zip(rows, rows.dropFirst())) {
                var isKept = false
                while !isKept, let other = new.dropFirst(passed).first {
                    if line == other {
                        isKept = true
                    } else if let right = upper.dropLast(passed).dropLast().last, let down = lower.dropLast(passed).last, right < down {
                        break
                    }
                    passed += 1
                }
                if !isKept { touched.append(number) }
            }
            return touched
        }

        package var spans: Swift.String {
            var spans: [(first: Swift.Int, last: Swift.Int)] = []
            for line in lines {
                var first = line
                if let span = spans.last, span.last == line &- 1 {
                    first = span.first
                    spans = spans.dropLast()
                }
                spans.append((first, line))
            }
            return spans.map { $0 == $1 ? "\($0)" : "\($0)-\($1)" }.joined(separator: ", ")
        }

        private static let newline = Byte(0x0A)

        private static func split(_ bytes: [Byte]) -> [Swift.ArraySlice<Byte>] {
            guard !bytes.isEmpty else { return [] }
            let lines = bytes.split(separator: newline, omittingEmptySubsequences: false)
            return bytes.last == newline ? lines.dropLast() : lines
        }
    }
#endif
