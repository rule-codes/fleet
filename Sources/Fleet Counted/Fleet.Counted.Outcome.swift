#if Command
    package import File_System
    package import Fleet

    extension Fleet.Counted {
        package struct Outcome: Sendable, Hashable {
            package var failed: Swift.Set<Swift.String> = []
            package var messages: [Swift.String: Swift.String] = [:]
            package var counted: [Swift.String: Swift.Int] = [:]
            package var expected: [Swift.String: Swift.Int] = [:]
            package var tests: [Swift.String: Swift.String] = [:]
            package var grown: [Swift.String: Grown] = [:]
            package var crashed: Swift.String?
            package var open: [Swift.String] = []
            package var trapped: Swift.String?
            package var timedOut: Swift.Set<Swift.String> = []
            package var stuck: Swift.Set<Swift.String> = []
            package var elsewhere = false
            package var ambiguous: Swift.Set<Swift.String> = []

            package init() {}
        }
    }

    extension Fleet.Counted.Outcome {
        package static func build(_ output: Swift.String, file: File.Path.Component, suite: Fleet.Counted.Suite) -> Self {
            var outcome = Self()
            var expanded: Swift.Substring?
            for line in plain(output).split(separator: "\n") {
                let owner = Self.place(line, file: file).flatMap { suite.owners[$0] }
                guard line.contains(": error:") else {
                    guard let error = expanded, let owner, Self.isExpansion(line) else { continue }
                    expanded = nil
                    outcome.take(error, of: owner)
                    continue
                }
                if expanded != nil { outcome.elsewhere = true }
                expanded = owner == nil ? line : nil
                guard let owner else { continue }
                outcome.take(line, of: owner)
                if let name = Self.ambiguous(line) { outcome.ambiguous.insert(name) }
            }
            if expanded != nil { outcome.elsewhere = true }
            return outcome
        }

        private mutating func take(_ error: Swift.Substring, of owner: Swift.String) {
            failed.insert(owner)
            guard messages[owner] == nil, let range = error.firstRange(of: ": error: ") else { return }
            messages[owner] = Swift.String(error[range.upperBound...])
        }

        private static func isExpansion(_ line: Swift.Substring) -> Swift.Bool {
            line.contains("note: expanded code originates here") || line.contains("note: in expansion of macro ")
        }

        package static func run(_ output: Swift.String, file: File.Path.Component, suite: Fleet.Counted.Suite) -> Self {
            var outcome = Self()
            var open: [Swift.String] = []
            for line in plain(output).split(separator: "\n") {
                if let test = Self.test(in: line).map(Self.named) {
                    if line.contains("\" started") {
                        open.append(test)
                    } else if line.contains("\" passed after") || line.contains("\" failed after") {
                        open.removeAll { $0 == test }
                    }
                }
                if line.contains("Fatal error: 'try!'"), let place = Self.place(line, file: file) {
                    outcome.trapped = suite.owners[place]
                }
                let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
                if fields.count == 4, fields[0].hasSuffix(Fleet.Counted.Suite.Marker.timedOut), fields[3] == suite.module {
                    outcome.timedOut.insert(Swift.String(fields[1]))
                    continue
                }
                if fields.count == 4, fields[0].hasSuffix(Fleet.Counted.Suite.Marker.stuck), fields[3] == suite.module {
                    outcome.stuck.insert(Self.named(Swift.String(fields[1])))
                    continue
                }
                if fields.count == 6, fields[0].hasSuffix(Fleet.Counted.Suite.Marker.grown), fields[5] == suite.module,
                    let size = Swift.Int(fields[2]), let calls = Swift.Int(fields[3]), let bytes = Swift.Int(fields[4])
                {
                    outcome.grown[Swift.String(fields[1]), default: .init()].amounts.append(.init(size: size, calls: calls, bytes: bytes))
                    continue
                }
                guard fields.count == 5, fields[0].hasSuffix(Fleet.Counted.Suite.Marker.counted), fields[4] == suite.module,
                    let count = Swift.Int(fields[2]), let expected = Swift.Int(fields[3])
                else { continue }
                outcome.counted[Swift.String(fields[1])] = count
                outcome.expected[Swift.String(fields[1])] = expected
                outcome.tests[Swift.String(fields[1])] = open.last
            }
            outcome.crashed = open.last
            outcome.open = open
            return outcome
        }

        package static func errors(_ output: Swift.String) -> [Swift.String] {
            var seen: Swift.Set<Swift.String> = []
            var lines: [Swift.String] = []
            let all = plain(output).split(separator: "\n").map(Swift.String.init)
            for line in all where line.contains("error:") && !line.hasPrefix("error: Build failed") && !line.contains("failed with a nonzero exit code") {
                if seen.insert(line).inserted { lines.append(line) }
            }
            return lines.isEmpty ? all.filter { !$0.allSatisfy(\.isWhitespace) }.suffix(20).map { $0 } : lines
        }

        package static func reasons(_ output: Swift.String, signal: Swift.Int?) -> [Swift.String] {
            if let signal { return ["the build was stopped by signal \(signal), as when memory runs out"] }
            return errors(output)
        }

        package static func cause(_ lines: [Swift.String]) -> Swift.String? {
            lines.first { $0.contains(": error: ") } ?? lines.first
        }

        package static func written(_ output: Swift.String, test: Swift.String) -> Swift.String? {
            let folder = "/Tests/\(test)/Written/"
            let target = test.hasSuffix(" Allocations") ? Swift.String(test.dropLast(12)) : test
            for line in plain(output).split(separator: "\n") where line.contains(": error: ") {
                guard let start = line.firstRange(of: folder) else { continue }
                let rest = line[start.upperBound...]
                guard let end = rest.firstRange(of: ".swift:") else { continue }
                var parts = rest[..<end.lowerBound].split(separator: "/").map(Swift.String.init)
                guard let copy = parts.popLast() else { continue }
                let prefix = (["Written"] + parts).joined(separator: " ") + " "
                parts.append(copy.hasPrefix(prefix) ? Swift.String(copy.dropFirst(prefix.count)) : copy)
                return "Tests/Allocations/\(target)/\(parts.joined(separator: "/")).swift:\(rest[end.upperBound...])"
            }
            return nil
        }

        package static func unnamed(_ output: Swift.String, test: Swift.String) -> Swift.Bool {
            plain(output).split(separator: "\n").contains { $0.contains("/Tests/\(test)/\(Fleet.Counted.Suite.names):") && $0.contains(": error: ") }
        }

        package static func unlinked(_ output: Swift.String) -> Swift.Bool {
            plain(output).split(separator: "\n").contains { $0.contains("error: module name \"") && $0.hasSuffix("\" is not a valid identifier") }
        }

        static func ambiguous(_ line: Swift.Substring) -> Swift.String? {
            guard let start = line.firstRange(of: ": error: '") else { return nil }
            let rest = line[start.upperBound...]
            guard let end = rest.firstRange(of: "' is ambiguous for type lookup in this context") else { return nil }
            return Swift.String(rest[..<end.lowerBound])
        }

        package static func dependencies(_ output: Swift.String, package: Swift.String) -> [Swift.String] {
            var found: Swift.Set<Swift.String> = []
            for line in plain(output).split(separator: "\n") where line.contains(": error:") {
                guard let range = line.firstRange(of: "/checkouts/") else { continue }
                let name = line[range.upperBound...].prefix { $0 != "/" }
                if !name.isEmpty, name.lowercased() != package.lowercased() { found.insert(Swift.String(name)) }
            }
            return found.sorted()
        }

        static func plain(_ text: Swift.String) -> Swift.String {
            var result = Swift.String.UnicodeScalarView()
            var rest = Swift.Substring(text).unicodeScalars
            while let scalar = rest.popFirst() {
                if scalar.value == 0x1B {
                    skip(&rest)
                } else if scalar == "\n" || scalar == "\t" || scalar.properties.generalCategory != .control {
                    result.append(scalar)
                }
            }
            return Swift.String(result)
        }

        private static func skip(_ rest: inout Swift.Substring.UnicodeScalarView) {
            guard let kind = rest.popFirst() else { return }
            switch kind {
            case "[":
                while let scalar = rest.popFirst(), !(0x40...0x7E).contains(scalar.value) {}

            case "]", "P", "^", "_":
                while let scalar = rest.popFirst(), scalar != "\u{07}" {
                    guard scalar == "\u{1B}" else { continue }
                    _ = rest.popFirst()
                    return
                }

            case " "..."/":
                while let scalar = rest.popFirst(), (0x20...0x2F).contains(scalar.value) {}

            default:
                return
            }
        }

        static func place(_ line: Swift.Substring, file: File.Path.Component) -> Swift.Int? {
            guard let range = line.firstRange(of: "\(file):") else { return nil }
            let digits = line[range.upperBound...].prefix { $0.isNumber }
            return Swift.Int(digits)
        }

        package static func named(_ test: Swift.String) -> Swift.String {
            let name = test.hasSuffix("()") ? test.dropLast(2) : test[...]
            return name.first == "`" && name.last == "`" ? Swift.String(name.dropFirst().dropLast()) : Swift.String(name)
        }

        static func test(in line: Swift.Substring) -> Swift.String? {
            guard let start = line.firstRange(of: "Test \"") else { return nil }
            let parts = line[start.upperBound...].split(separator: "\" ", omittingEmptySubsequences: false)
            return parts.count > 1 ? parts.dropLast().joined(separator: "\" ") : nil
        }
    }
#endif
