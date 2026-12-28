#if Command
    import Console
    import Fleet

    extension Fleet.Application.Allocations {
        enum Verdict: Swift.Equatable {
            case pass(tests: Swift.Int)
            case noSuite
            case buildFails
            case testsFail
            case notRun
        }
    }

    extension Fleet.Application.Allocations.Verdict {
        var line: Swift.String {
            switch self {
            case .pass(let tests): "pass: \(tests) counted tests ran in a release build and held"

            case .noSuite:
                "fail: no counted suite (a test file guarded by `!DEBUG` that calls `Allocation.Count.measure`)"

            case .buildFails: "fail: the release test build fails"
            case .testsFail: "fail: a counted test failed in the release build"
            case .notRun: "fail: no counted test ran in the release build"
            }
        }
    }

    extension Fleet.Application.Allocations {

        static func isCountedSuite(_ text: Swift.String) -> Swift.Bool {
            guard let first = text.split(separator: "\n", omittingEmptySubsequences: true).first else {
                return false
            }
            return first.hasPrefix("#if") && first.contains("!DEBUG")
                && text.contains("Allocation.Count.measure")
        }

        static func passed(in output: Swift.String) -> Swift.Int {
            output.split(separator: "\n").count { line in
                line.contains("Test \"") && line.contains("\" passed after")
            }
        }

        func verdict() async throws(Fleet::Fleet.Error) -> Verdict {
            try await Self.verdict(suites: Self.countedSuites(under: "Tests", where: Self.isCountedSuite), flags: [])
        }

        static func verdict(suites: [Swift.String], flags: [Swift.String]) async throws(Fleet::Fleet.Error) -> Verdict {
            guard !suites.isEmpty else { return .noSuite }
            let build = try await Fleet.Application.Sweep.Lint.run(
                ["swift", "build", "-c", "release", "--build-tests"] + flags
            )
            guard build.code == 0 else {
                Console.Output.error(Fleet.Application.Sweep.Lint.first(build.err + build.out) + "\n")
                return .buildFails
            }
            var said = ""
            for suite in suites {
                let test = try await Fleet.Application.Sweep.Lint.run(
                    ["SWT_SWIFT_ERROR_BACKTRACING_ENABLED=0", "swift", "test", "-c", "release"] + flags
                        + ["--skip-build", "--filter", suite]
                )
                guard test.code == 0 else { return .testsFail }
                said += test.out + test.err + "\n"
            }
            let passed = Self.passed(in: said)
            return passed > 0 ? .pass(tests: passed) : .notRun
        }

        static func countedSuites(
            under directory: Swift.String,
            where isCounted: (Swift.String) -> Swift.Bool
        ) throws(Fleet::Fleet.Error)
            -> [Swift.String]
        {
            var suites: Swift.Set<Swift.String> = []
            for path in try Self.swiftFiles(under: directory) {
                let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(path))
                guard isCounted(text) else { continue }
                suites.insert(suite(in: text) ?? "Performance")
            }
            return suites.sorted()
        }

        static func suite(in text: Swift.String) -> Swift.String? {
            guard let marker = text.firstRange(of: "@Suite") else { return nil }
            let rest = text[marker.upperBound...]
            guard let declaration = rest.firstRange(of: "struct ") else { return nil }
            let name = rest[declaration.upperBound...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }
            return name.isEmpty ? nil : Swift.String(name)
        }
    }
#endif
