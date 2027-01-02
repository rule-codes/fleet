#if Command
    internal import Cardinal
    import Fleet
    import Fleet_Composition
    package import Sweep

    extension Fleet.Sweep {
        package struct Reason: Swift.Sendable, Swift.Hashable {
            package var error: Swift.String?
            package var failed: [Swift.String]
            package var failures: Swift.Int
            package var issues: [Swift.String]
            package var unshown: Swift.Int
            package var running: [Swift.String]
            package var trap: Swift.String?
            package var lines: [Swift.String]
        }
    }

    extension Fleet.Sweep.Reason {
        package init(log: Swift.String) {
            let lines = Fleet.Composition.Log.plain(log).split(separator: "\n", omittingEmptySubsequences: false).map(Swift.String.init)
            var error: (index: Swift.Int, line: Swift.String)?
            var failed: [Swift.String] = []
            var around: [Excerpt] = []
            var issues: [Swift.String] = []
            var shown: [Swift.String: [Swift.String]] = [:]
            var unshown: [Swift.String] = []
            func keep(_ line: Swift.String, of name: Swift.String) {
                let issue = Self.shortened(line.trimmed)
                guard !issues.contains(issue) else { return }
                guard shown[name, default: []].count < Self.most else {
                    unshown.append(issue)
                    return
                }
                shown[name, default: []].append(issue)
                issues.append(issue)
            }
            let unmeasured = Fleet.Composition.Log.unmeasured(in: log)
            var started: [Swift.String] = []
            var trap: (index: Swift.Int, line: Swift.String, running: [Swift.String])?
            var arguments: Swift.Int?
            for (index, line) in lines.enumerated() {
                if let first = arguments, index - first >= Self.echo { arguments = nil }
                if arguments != nil || Self.arguments(line) {
                    if line.hasSuffix(" started.") {
                        arguments = nil
                    } else if arguments == nil {
                        arguments = index
                    }
                    continue
                }
                if error == nil, Self.compiler(line) {
                    error = (index, Self.shortened(line))
                }
                if let test = Self.test(line), unmeasured.contains(test.name) {
                    if test.event != .started { started.removeAll { $0 == test.name } } else { started.append(test.name) }
                } else if let test = Self.test(line) {
                    switch test.event {
                    case .started:
                        started.append(test.name)

                    case .passed, .skipped:
                        started.removeAll { $0 == test.name }

                    case .failed:
                        started.removeAll { $0 == test.name }
                        if !failed.contains(test.name) { failed.append(test.name) }
                        if around.count < Self.most { around.append(.init(before: 2, line: index, after: 0)) }

                    case .issue:
                        if !failed.contains(test.name) { failed.append(test.name) }
                        if around.count < Self.most { around.append(.init(before: 0, line: index, after: 1)) }
                        keep(line, of: test.name)
                    }
                }
                if let name = Self.expectation(line), !unmeasured.contains(name) {
                    keep(line, of: name)
                }
                if trap == nil, Self.trapped(line) {
                    trap = (index, Self.shortened(line.trimmed), started)
                }
            }
            self.error = error?.line
            self.failed = Swift.Array(Fleet.Sweep.first(Self.most, of: failed))
            self.failures = failed.count
            self.issues = issues
            self.unshown = unshown.count
            self.running = trap.map { Swift.Array(Fleet.Sweep.last(Self.most, of: $0.running)) } ?? []
            self.trap = trap?.line
            if let error { around.append(.init(before: 0, line: error.index, after: 4)) }
            if let trap { around.append(.init(before: 3, line: trap.index, after: 2)) }
            self.lines = Self.excerpt(lines, around: around)
        }

        package var text: Swift.String? {
            var head: [Swift.String] = []
            if let error { head.append("error: \(Self.cut(error, 400))") }
            if !failed.isEmpty {
                let more = failures > failed.count ? " and \(failures - failed.count) more" : ""
                head.append("failed (\(failures)): \(failed.map { Self.cut($0, 120) }.joined(separator: ", "))\(more)")
            }
            if let trap {
                let running = running.isEmpty ? "" : " while \(running.map { Self.cut($0, 120) }.joined(separator: ", ")) ran"
                head.append("trapped\(running): \(Self.cut(trap, 300))")
            }
            guard !head.isEmpty || !issues.isEmpty else { return nil }
            var text = Swift.String(Fleet.Sweep.first(Self.limit, of: head.joined(separator: "\n")))
            var excerpt = ""
            var room = Fleet.Sweep.rest(of: Self.limit, without: [text.count])
            if !lines.isEmpty, room > 0 {
                excerpt = "\nlog:"
                room -= excerpt.count
                for line in lines {
                    let next = "\n" + Self.cut(line, 300)
                    guard next.count <= room else { break }
                    excerpt += next
                    room -= next.count
                }
            }
            if !issues.isEmpty {
                let more = unshown > 0 ? "\nand \(unshown) more issues" : ""
                text += (text.isEmpty ? "" : "\n") + "issues:\n" + issues.joined(separator: "\n") + more
            }
            return text + excerpt
        }
    }

    extension Fleet.Sweep.Reason {
        package static func result(_ result: Sweep::Sweep.Result, log: Swift.String) -> Sweep::Sweep.Result {
            guard result.state == .red, !result.detail.contains(" hung: "), let text = Self(log: log).text else { return result }
            var result = result
            result.detail = text
            return result
        }
    }

    extension Fleet.Sweep.Reason {
        static func test(_ line: Swift.String) -> (name: Swift.String, event: Event)? {
            if let range = line.firstRange(of: "Test Case '") {
                let rest = line[range.upperBound...]
                guard let close = rest.firstIndex(of: "'") else { return nil }
                let name = Swift.String(rest[..<close])
                let after = rest[rest.index(after: close)...]
                if after.hasPrefix(" started") { return (name, .started) }
                if after.hasPrefix(" passed") { return (name, .passed) }
                if after.hasPrefix(" skipped") { return (name, .skipped) }
                if after.hasPrefix(" failed") { return (name, .failed) }
                return nil
            }
            guard let range = line.firstRange(of: "Test "), line[..<range.lowerBound].count <= 3,
                !line[range.upperBound...].hasPrefix("run ")
            else { return nil }
            let rest = line[range.upperBound...]
            let events: [(Swift.String, Event)] = [
                (" started.", .started), (" passed after ", .passed), (" skipped", .skipped),
                (" failed after ", .failed), (" recorded an issue", .issue),
            ]
            for (word, event) in events {
                guard let found = rest.firstRange(of: word) else { continue }
                var name = rest[..<found.lowerBound]
                if let cases = name.firstRange(of: " with ") { name = name[..<cases.lowerBound] }
                guard !name.isEmpty else { return nil }
                return (Swift.String(name), event)
            }
            return nil
        }

        static func expectation(_ line: Swift.String) -> Swift.String? {
            guard !compiler(line), let range = line.firstRange(of: ": error: ") else { return nil }
            let rest = line[range.upperBound...]
            guard let colon = rest.firstRange(of: " : ") else { return nil }
            return Swift.String(rest[..<colon.lowerBound])
        }

        package static func compiler(_ line: some Swift.StringProtocol) -> Swift.Bool {
            guard let range = line.firstRange(of: ": error: ") else { return false }
            let place = line[..<range.lowerBound].split(separator: ":", omittingEmptySubsequences: false)
            guard place.count >= 3 else { return false }
            let first = line.prefix { $0 != "/" && $0 != "\\" }
            guard !first.contains(" ") else { return false }
            return place.suffix(2).allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
        }

        static func arguments(_ line: Swift.String) -> Swift.Bool {
            guard let range = line.firstRange(of: "Test case passing ") else { return false }
            return line[..<range.lowerBound].count <= 3
        }

        static func trapped(_ line: Swift.String) -> Swift.Bool {
            let signs = [
                "Fatal error", "Precondition failed", "Assertion failed", "exited with signal", "unexpected signal",
                "Illegal instruction", "Segmentation fault", "Trace/breakpoint trap", "Bus error", "Abort trap",
            ]
            return signs.contains { line.contains($0) }
        }

        package static func shortened(_ line: Swift.String) -> Swift.String {
            var text = line
            for folder in ["fleet", "checkouts"] {
                for separator in ["/", "\\"] {
                    let marker = "\(separator)\(folder)\(separator)"
                    while let range = text.firstRange(of: marker) {
                        let kept = text[..<range.lowerBound].reversed().drop { $0 != " " && $0 != "'" && $0 != "\"" }.reversed()
                        text = Swift.String(kept) + folder + "/" + text[range.upperBound...]
                    }
                }
            }
            return text
        }

        static func excerpt(_ lines: [Swift.String], around marks: [Excerpt]) -> [Swift.String] {
            var excerpt: [Swift.String] = []
            var isCut = false
            for (offset, line) in lines.enumerated() {
                let place = Cardinal(UInt(clamping: offset))
                guard marks.contains(where: { $0.first <= place && place <= $0.last }) else {
                    isCut = true
                    continue
                }
                if isCut { excerpt.append("…") }
                isCut = false
                if !line.trimmed.isEmpty { excerpt.append(shortened(line)) }
            }
            return excerpt
        }

        static func cut(_ text: Swift.String, _ most: Swift.Int) -> Swift.String {
            text.count <= most ? text : Swift.String(text.prefix(most - 1)) + "…"
        }
    }

    extension Swift.String {
        fileprivate var trimmed: Swift.String {
            Swift.String(drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed())
        }
    }

    extension Fleet.Sweep.Reason {

        package static let limit = 2000
        package static let most = 10
        static let echo = 20
    }
#endif
