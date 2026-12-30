#if Command
    package import Fleet
    package import Fleet_Sweep
    internal import Package

    extension Fleet.Fork.Oracle {
        package struct Listing: Swift.Sendable, Swift.Equatable {
            package var tests: [Swift.String]

            package init(tests: [Swift.String]) {
                self.tests = tests
            }
        }
    }

    extension Fleet.Fork.Oracle.Listing {
        package init(output: Swift.String) {
            var seen: Swift.Set<Swift.String> = []
            let lines = output.split(whereSeparator: \.isNewline).map(Swift.String.init)
            self.init(tests: lines.filter { Self.names(test: $0) && seen.insert($0).inserted })
        }

        package func missing(in reports: [Swift.String]) -> Self {
            let reported = Swift.Set(Fleet.Sweep.XUnit.tests(in: reports).map(Self.dotted))
            return .init(tests: tests.filter { !reported.contains(Self.dotted($0)) })
        }

        package func failed(_ failures: [Fleet.Sweep.XUnit.Failure]) -> Self {
            let failed = Swift.Set(failures.map(Self.dotted))
            return .init(tests: tests.filter { failed.contains(Self.dotted($0)) })
        }

        package func passed(in reports: [Swift.String]) -> Self {
            let outcomes = Fleet.Sweep.XUnit.outcomes(in: reports)
            let passed = Swift.Set(outcomes.filter(\.value).keys.map(Self.dotted))
            return .init(tests: tests.filter { passed.contains(Self.dotted($0)) })
        }

        package func unfailed(_ failures: [Fleet.Sweep.XUnit.Failure]) -> [Fleet.Sweep.XUnit.Failure] {
            let passed = Swift.Set(tests.map(Self.dotted))
            return failures.filter { !passed.contains(Self.dotted($0)) }
        }

        package func known(among names: [Swift.String]) -> Swift.Set<Swift.String> {
            let listed = Swift.Set(tests.map(Self.dotted))
            return Swift.Set(names.filter { listed.contains(Self.dotted($0)) })
        }

        package func outside(_ targets: [Swift.String]) -> Self {
            let modules = Swift.Set(targets.map { Package::Package.Module(of: $0).name })
            return .init(tests: tests.filter { !modules.contains(Self.module(of: $0)) })
        }

        var suites: Swift.Set<Swift.String> { Swift.Set(tests.map { Self.parts(of: $0).suite }) }

        static func key(of classname: Swift.String, among suites: Swift.Set<Swift.String>) -> Swift.String {
            suites.contains(classname) ? classname : module(of: classname)
        }

        package var halves: [Self] {
            guard tests.count > 1 else { return tests.isEmpty ? [] : [self] }
            let middle = tests.count / 2
            return [.init(tests: .init(tests.prefix(middle))), .init(tests: .init(tests.dropFirst(middle)))]
        }

        package var filters: [Swift.String] {
            tests.flatMap { ["--filter", "^\(Self.escaped($0))(/|$)"] }
        }

        package func failures(message: Swift.String) -> [Fleet.Sweep.XUnit.Failure] {
            tests.map { test in
                let (suite, name) = Self.parts(of: test)
                return .init(suite: suite, name: name, message: message)
            }
        }

        package func tally(
            of targets: [Swift.String],
            reports: [Swift.String],
            ended: [Fleet.Sweep.XUnit.Failure],
            failures: [Fleet.Sweep.XUnit.Failure],
            alone: Self,
            extended: Self = .init(tests: [])
        ) -> Swift.String {
            let modules = Swift.Set(targets.map { Package::Package.Module(of: $0).name })
            let suites = extended.suites
            let theirs = modules.union(suites)
            let named = Swift.Set(extended.tests.map(Self.dotted))
            func holds(_ test: Swift.String) -> Swift.Bool {
                modules.contains(Self.module(of: test)) || named.contains(Self.dotted(test))
            }
            func isTheirs(_ suite: Swift.String) -> Swift.Bool { theirs.contains(Self.key(of: suite, among: suites)) }
            let counted = Fleet.Sweep.XUnit(reports: reports) { Self.key(of: Swift.String($0), among: suites) }.modules
                .filter { theirs.contains($0.key) }.values
            let lost = ended.count { isTheirs($0.suite) }
            let ran = counted.reduce(lost) { $0 &+ $1.tests }
            let recovered = alone.tests.count(where: holds)
            let unpassed = counted.reduce(lost) { $0 &+ $1.failed } &- recovered
            let failed = failures.count { isTheirs($0.suite) }
            let skipped = counted.reduce(0) { $0 &+ $1.skipped }
            let listed = tests.count(where: holds)
            return "\(listed) listed, \(ran) ran, \(ran &- unpassed &- skipped) passed, \(failed) failed, \(skipped) skipped, \(unpassed &- failed) not measured"
        }

        static func names(test line: Swift.String) -> Swift.Bool {
            if isObjectiveC(line) { return true }
            let extended = line.hasPrefix("(extension in ")
            guard extended || line.first.map({ $0.isLetter || $0 == "_" }) == true, let dot = line.firstIndex(of: ".") else { return false }
            guard extended || !line[..<dot].contains(where: { " :/".contains($0) }) else { return false }
            return line.hasSuffix(")") || (line.contains("/") && !line.contains(" "))
        }

        private static func isObjectiveC(_ line: Swift.String) -> Swift.Bool {
            let parts = line.split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2, parts[0].first?.isNumber == false, parts[1].hasPrefix("test") else { return false }
            return parts.allSatisfy { $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } }
        }

        package static func classes(inObjectiveC text: Swift.String) -> [Swift.String] {
            text.split(whereSeparator: \.isNewline).compactMap { line in
                let words = line.split { $0 == " " || $0 == "\t" }
                guard words.count > 1, words[0] == "@implementation" else { return nil }
                return Swift.String(words[1].prefix { $0.isLetter || $0.isNumber || $0 == "_" })
            }
        }

        static func module(of test: Swift.String) -> Swift.String {
            Swift.String(test.prefix { $0 != "." && $0 != "/" })
        }

        static func dotted(_ test: Swift.String) -> Swift.String {
            Swift.String(test.map { $0 == "/" ? "." : $0 })
        }

        static func dotted(_ failure: Fleet.Sweep.XUnit.Failure) -> Swift.String {
            dotted("\(failure.suite).\(failure.name)")
        }

        static func escaped(_ test: Swift.String) -> Swift.String {
            test.reduce(into: "") { text, character in
                if "\\^$.|?*+()[]{}".contains(character) { text.append("\\") }
                text.append(character)
            }
        }

        static func parts(of test: Swift.String) -> (suite: Swift.String, name: Swift.String) {
            var quoted = false
            var suite: Swift.String?
            var name = ""
            for character in test {
                if character == "`" { quoted = !quoted }
                if character == "/", !quoted {
                    suite = (suite.map { "\($0)/" } ?? "") + name
                    name = ""
                } else {
                    name.append(character)
                }
            }
            if let suite { return (dotted(suite), name) }
            guard let dot = test.firstIndex(of: ".") else { return ("", test) }
            return (dotted(Swift.String(test[..<dot])), Swift.String(test[test.index(after: dot)...]))
        }
    }
#endif
